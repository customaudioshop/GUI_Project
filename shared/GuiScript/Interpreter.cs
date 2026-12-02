using System.Globalization;

namespace GuiScript;

/// <summary>Where a running script's effects go: the player implements this.</summary>
public interface IScriptHost
{
    /// <summary>
    /// Runs one command. Arguments are already checked against the command's parameters:
    /// numbers are <see cref="double"/>, text and page names <see cref="string"/>, flags
    /// <see cref="bool"/>, and a device or choice is its name as a string.
    /// </summary>
    void Execute(string command, IReadOnlyList<object> args);

    /// <summary>Pauses for <paramref name="milliseconds"/> (the <c>wait</c> command).</summary>
    Task WaitAsync(int milliseconds, CancellationToken cancel);
}

/// <summary>A script failed while running, for example a value outside a command's range.</summary>
public sealed class ScriptRuntimeException : Exception
{
    public SourceSpan Span { get; }
    public ScriptRuntimeException(string message, SourceSpan span) : base(message) => Span = span;
}

/// <summary>
/// Runs a checked script. The checker cannot know values such as <c>$value</c>, so every
/// command argument is checked again here against the same <see cref="ParamSpec"/>.
/// Scripts always end: repeat counts are fixed, there is no while, and the number of
/// statements run is capped.
/// </summary>
public sealed class Interpreter
{
    private readonly ValidationContext _ctx;

    public Interpreter(ValidationContext context) => _ctx = context;

    public async Task RunAsync(ScriptAst ast, IReadOnlyDictionary<string, object> variables,
        IScriptHost host, CancellationToken cancel = default)
    {
        var run = new Run(_ctx, new Dictionary<string, object>(variables), host, cancel);
        await run.BlockAsync(ast.Body);
    }

    /// <summary>Checks <paramref name="source"/> and runs it. Throws if it has errors.</summary>
    public async Task RunAsync(string source, IReadOnlyDictionary<string, object> variables,
        IScriptHost host, CancellationToken cancel = default)
    {
        var result = ScriptChecker.Check(source, _ctx);
        if (!result.IsValid)
        {
            var first = result.Diagnostics.First(d => d.Severity == DiagnosticSeverity.Error);
            throw new ScriptRuntimeException($"{first.Code}: {first.Message}", first.Span);
        }
        await RunAsync(result.Ast, variables, host, cancel);
    }

    private sealed class Run
    {
        private readonly ValidationContext _ctx;
        private readonly Dictionary<string, object> _vars;
        private readonly IScriptHost _host;
        private readonly CancellationToken _cancel;
        private int _steps;

        public Run(ValidationContext ctx, Dictionary<string, object> vars, IScriptHost host, CancellationToken cancel)
        {
            _ctx = ctx;
            _vars = vars;
            _host = host;
            _cancel = cancel;
        }

        public async Task BlockAsync(IReadOnlyList<Stmt> body)
        {
            foreach (var stmt in body)
            {
                _cancel.ThrowIfCancellationRequested();
                if (++_steps > _ctx.Limits.MaxSteps)
                    throw new ScriptRuntimeException(
                        $"The script ran more than {_ctx.Limits.MaxSteps} statements and was stopped", stmt.Span);
                await StatementAsync(stmt);
            }
        }

        private async Task StatementAsync(Stmt stmt)
        {
            switch (stmt)
            {
                case SetStmt set:
                    _vars[set.Variable] = Eval(set.Value);
                    break;
                case IfStmt ifStmt:
                    foreach (var branch in ifStmt.Branches)
                    {
                        if (Eval(branch.Condition) is true)
                        {
                            await BlockAsync(branch.Body);
                            return;
                        }
                    }
                    if (ifStmt.ElseBody != null) await BlockAsync(ifStmt.ElseBody);
                    break;
                case RepeatStmt repeat:
                    int times = (int)(double)Eval(repeat.Count);
                    for (int i = 0; i < times; i++) await BlockAsync(repeat.Body);
                    break;
                case CommandStmt command:
                    await CommandAsync(command);
                    break;
            }
        }

        private async Task CommandAsync(CommandStmt command)
        {
            if (!_ctx.Commands.TryGet(command.Name, out var spec))
                throw new ScriptRuntimeException($"Unknown command '{command.Name}'", command.Span);
            if (command.Args.Count != spec.Params.Count)
                throw new ScriptRuntimeException($"'{spec.Name}' takes {spec.Params.Count} argument(s)", command.Span);

            var args = new List<object>();
            for (int i = 0; i < spec.Params.Count; i++)
                args.Add(CheckedArgument(spec, spec.Params[i], command.Args[i]));

            if (spec.Name == "wait")
                await _host.WaitAsync((int)(double)args[0], _cancel);
            else
                _host.Execute(spec.Name, args);
        }

        private object CheckedArgument(CommandSpec command, ParamSpec param, Expr arg)
        {
            // A bare name is a device or a choice; everything else is a value.
            object value = arg is NameExpr name ? name.Name : Eval(arg);
            switch (param.Kind)
            {
                case ParamKind.Number:
                    if (value is not double n) throw Bad(arg, param, "a number");
                    if (param.IntegerOnly && n != Math.Floor(n))
                        throw Fail(arg, $"<{param.Name}> must be a whole number, got {Text(n)}. Round it, e.g. round(...)");
                    if (n < param.Min || n > param.Max)
                        throw Fail(arg, $"<{param.Name}> of '{command.Name}' must be {Range(param)}, got {Text(n)}");
                    return n;
                case ParamKind.Bool:
                    return value is bool ? value : throw Bad(arg, param, "true/false");
                case ParamKind.String:
                    return value is string or double ? Text(value) : throw Bad(arg, param, "text");
                case ParamKind.Any:
                    return value;
                case ParamKind.Device:
                    if (value is not string device || !_ctx.Devices.TryGetValue(device, out var protocol))
                        throw Fail(arg, $"Unknown device '{value}'");
                    if (param.Options.Count > 0 && !param.Options.Contains(protocol))
                        throw Fail(arg, $"'{command.Name}' can't use '{device}' ({protocol})");
                    return device;
                case ParamKind.Page:
                    if (value is not string page || !_ctx.Pages.Contains(page))
                        throw Fail(arg, $"There is no page \"{value}\"");
                    return page;
                case ParamKind.Choice:
                    if (value is not string choice || !param.Options.Contains(choice))
                        throw Fail(arg, $"'{value}' is not valid for <{param.Name}>. Use one of: {string.Join(", ", param.Options)}");
                    return choice;
                case ParamKind.Hex:
                    if (value is not string hex || !HexBytes.TryParse(hex, out _))
                        throw Fail(arg, $"\"{value}\" is not valid hex");
                    return hex;
            }
            return value;
        }

        private object Eval(Expr expr)
        {
            switch (expr)
            {
                case NumberExpr n:
                    return n.Value;
                case BoolExpr b:
                    return b.Value;
                case StringExpr s:
                    return string.Concat(s.Parts.Select(p => p.IsVariable ? Text(Lookup(p.Value, p.Span)) : p.Value));
                case VariableExpr v:
                    return Lookup(v.Name, v.Span);
                case UnaryExpr u:
                    var operand = Eval(u.Operand);
                    return u.Op == TokenKind.Not ? !(bool)operand : -(double)operand;
                case BinaryExpr b:
                    return Binary(b);
                case CallExpr c:
                    return Call(c);
                default:
                    throw Fail(expr, "This cannot be evaluated");
            }
        }

        private object Lookup(string name, SourceSpan span) =>
            _vars.TryGetValue(name, out var value)
                ? value
                : throw new ScriptRuntimeException($"${name} has no value", span);

        private object Binary(BinaryExpr b)
        {
            // and / or stop early, so the right side is not evaluated when it can't matter.
            if (b.Op == TokenKind.And) return Eval(b.Left) is true && Eval(b.Right) is true;
            if (b.Op == TokenKind.Or) return Eval(b.Left) is true || Eval(b.Right) is true;

            var left = Eval(b.Left);
            var right = Eval(b.Right);
            if (b.Op == TokenKind.Plus && (left is string || right is string))
                return Text(left) + Text(right);
            if (b.Op == TokenKind.EqEq) return Equals(left, right);
            if (b.Op == TokenKind.NotEq) return !Equals(left, right);

            if (left is not double l || right is not double r)
                throw Fail(b, "That calculation needs numbers");
            switch (b.Op)
            {
                case TokenKind.Plus: return l + r;
                case TokenKind.Minus: return l - r;
                case TokenKind.Star: return l * r;
                case TokenKind.Slash:
                    if (r == 0) throw Fail(b.Right, "Division by zero");
                    return l / r;
                case TokenKind.Percent:
                    if (r == 0) throw Fail(b.Right, "Division by zero");
                    return l % r;
                case TokenKind.Less: return l < r;
                case TokenKind.LessEq: return l <= r;
                case TokenKind.Greater: return l > r;
                case TokenKind.GreaterEq: return l >= r;
            }
            throw Fail(b, "Unknown operator");
        }

        private object Call(CallExpr call)
        {
            var a = call.Args.Select(Eval).ToList();
            double N(int i) => a[i] is double d ? d : throw Fail(call.Args[i], $"{call.Name}() needs a number");
            switch (call.Name)
            {
                case "clamp": return Math.Clamp(N(0), Math.Min(N(1), N(2)), Math.Max(N(1), N(2)));
                case "min": return Math.Min(N(0), N(1));
                case "max": return Math.Max(N(0), N(1));
                case "round": return Math.Round(N(0), MidpointRounding.AwayFromZero);
                case "floor": return Math.Floor(N(0));
                case "ceil": return Math.Ceiling(N(0));
                case "abs": return Math.Abs(N(0));
                case "scale":
                    if (N(1) == N(2)) throw Fail(call, "scale() needs inMin and inMax to differ");
                    return N(3) + (N(0) - N(1)) * (N(4) - N(3)) / (N(2) - N(1));
                case "str": return Text(a[0]);
                case "num":
                    if (a[0] is string s && double.TryParse(s.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed))
                        return parsed;
                    throw Fail(call.Args[0], $"\"{a[0]}\" is not a number");
            }
            throw Fail(call, $"Unknown function '{call.Name}'");
        }

        private static string Text(object value) => value switch
        {
            double d => d.ToString(CultureInfo.InvariantCulture),
            bool b => b ? "true" : "false",
            _ => value.ToString() ?? "",
        };

        private static string Range(ParamSpec p) => (p.Min, p.Max) switch
        {
            ({ } min, { } max) => $"from {Text(min)} to {Text(max)}",
            ({ } min, null) => $"at least {Text(min)}",
            (null, { } max) => $"at most {Text(max)}",
            _ => "any number",
        };

        private static ScriptRuntimeException Fail(Expr at, string message) => new(message, at.Span);

        private static ScriptRuntimeException Bad(Expr at, ParamSpec param, string wanted) =>
            new($"<{param.Name}> needs {wanted}", at.Span);
    }
}
