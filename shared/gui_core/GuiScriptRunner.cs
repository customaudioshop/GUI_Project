using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Godot;
using GuiScript;

/// <summary>
/// GDScript's door to GuiScript: checks scripts while they are typed and runs them when
/// a widget event fires. The Player and the Builder's Play window each own one.
///
/// Commands that reach a device (send, dmx, midi.cc …) come out as <see cref="CommandRequested"/>
/// for the host to carry out; page, log and quit have their own signals.
/// </summary>
[GlobalClass]
public partial class GuiScriptRunner : RefCounted
{
    /// <summary>A device command: its name and its checked arguments (numbers, text, flags).</summary>
    [Signal] public delegate void CommandRequestedEventHandler(string command, Godot.Collections.Array args);
    [Signal] public delegate void PageRequestedEventHandler(string pageId);
    [Signal] public delegate void LoggedEventHandler(string message);
    [Signal] public delegate void QuitRequestedEventHandler();
    /// <summary>A script stopped on an error while running.</summary>
    [Signal] public delegate void FailedEventHandler(string message, int line, int column);

    private readonly CommandRegistry _commands = BuiltIns.CreateCommands();
    private readonly FunctionRegistry _functions = BuiltIns.CreateFunctions();
    private readonly Dictionary<string, string> _devices = new();
    private readonly Dictionary<string, string> _pageIds = new();   // what a script may write → page id
    private CancellationTokenSource _cancel = new();

    /// <summary>
    /// What scripts may refer to: <paramref name="devices"/> is the package's "devices"
    /// (name → {protocol …}), <paramref name="pages"/> the pages as {id, name}.
    /// A script names a page by the name shown in the editor ("INPUT") or by its id; a name
    /// wins when it is also another page's id.
    /// </summary>
    public void Setup(Godot.Collections.Dictionary devices, Godot.Collections.Array pages)
    {
        _devices.Clear();
        foreach (var name in devices.Keys)
        {
            var device = devices[name].AsGodotDictionary();
            _devices[name.AsString()] = device.TryGetValue("protocol", out var p) ? p.AsString() : "";
        }
        _pageIds.Clear();
        var list = pages.Select(p => p.AsGodotDictionary()).ToList();
        foreach (var page in list) _pageIds.TryAdd(page["name"].AsString(), page["id"].AsString());
        foreach (var page in list) _pageIds.TryAdd(page["id"].AsString(), page["id"].AsString());
    }

    private ValidationContext Context(IEnumerable<string> variables)
    {
        var context = new ValidationContext
        {
            Commands = _commands,
            Functions = _functions,
            Devices = new Dictionary<string, string>(_devices),
            Pages = new HashSet<string>(_pageIds.Keys),
        };
        foreach (var name in variables) context.ContextVariables[name] = ScriptType.Number;
        return context;
    }

    /// <summary>
    /// Problems in <paramref name="source"/>, each a Dictionary with severity ("error" or
    /// "warning"), code, message, line and column. <paramref name="variables"/> names the
    /// read-only variables the widget provides (value, ch …).
    /// </summary>
    public Godot.Collections.Array Check(string source, Godot.Collections.Array variables)
    {
        var result = ScriptChecker.Check(source, Context(variables.Select(v => v.AsString())));
        var list = new Godot.Collections.Array();
        foreach (var d in result.Diagnostics)
        {
            list.Add(new Godot.Collections.Dictionary
            {
                ["severity"] = d.Severity == DiagnosticSeverity.Error ? "error" : "warning",
                ["code"] = d.Code,
                ["message"] = d.Message,
                ["line"] = d.Span.Line,
                ["column"] = d.Span.Column,
            });
        }
        return list;
    }

    /// <summary>True when the script has no errors (warnings are fine).</summary>
    public bool IsValid(string source, Godot.Collections.Array variables) =>
        ScriptChecker.Check(source, Context(variables.Select(v => v.AsString()))).IsValid;

    /// <summary>
    /// Checks and runs the script with the given variables (numbers). Does not wait for it
    /// to end: <c>wait</c> pauses only this script. Nothing runs if the check finds errors.
    /// </summary>
    public void Run(string source, Godot.Collections.Dictionary variables)
    {
        var values = new Dictionary<string, object>();
        foreach (var name in variables.Keys) values[name.AsString()] = variables[name].AsDouble();
        _ = RunAsync(source, values, _cancel.Token);
    }

    /// <summary>Stops every script that is waiting (a page switch, a new package).</summary>
    public void StopAll()
    {
        _cancel.Cancel();
        _cancel = new CancellationTokenSource();
    }

    private async Task RunAsync(string source, Dictionary<string, object> values, CancellationToken cancel)
    {
        try
        {
            var interpreter = new Interpreter(Context(values.Keys));
            await interpreter.RunAsync(source, values, new Host(this), cancel);
        }
        catch (OperationCanceledException)
        {
        }
        catch (ScriptRuntimeException e)
        {
            EmitSignal(SignalName.Failed, e.Message, e.Span.Line, e.Span.Column);
        }
        catch (Exception e)
        {
            GD.PushError("GuiScript: " + e);
        }
    }

    private sealed class Host : IScriptHost
    {
        private readonly GuiScriptRunner _runner;
        public Host(GuiScriptRunner runner) => _runner = runner;

        public void Execute(string command, IReadOnlyList<object> args)
        {
            switch (command)
            {
                case "page":
                    var word = (string)args[0];
                    _runner.EmitSignal(SignalName.PageRequested,
                        _runner._pageIds.TryGetValue(word, out var id) ? id : word);
                    break;
                case "log":
                    _runner.EmitSignal(SignalName.Logged, Text(args[0]));
                    break;
                case "quit":
                    _runner.EmitSignal(SignalName.QuitRequested);
                    break;
                default:
                    var list = new Godot.Collections.Array();
                    foreach (var a in args)
                    {
                        list.Add(a switch
                        {
                            double d => Variant.From(d),
                            bool b => Variant.From(b),
                            _ => Variant.From(a.ToString() ?? ""),
                        });
                    }
                    _runner.EmitSignal(SignalName.CommandRequested, command, list);
                    break;
            }
        }

        public async Task WaitAsync(int milliseconds, CancellationToken cancel)
        {
            if (Engine.GetMainLoop() is SceneTree tree)
                await tree.ToSignal(tree.CreateTimer(milliseconds / 1000.0), SceneTreeTimer.SignalName.Timeout);
            else
                await Task.Delay(milliseconds, cancel);
            cancel.ThrowIfCancellationRequested();
        }

        private static string Text(object value) => value switch
        {
            double d => d.ToString(System.Globalization.CultureInfo.InvariantCulture),
            bool b => b ? "true" : "false",
            _ => value.ToString() ?? "",
        };
    }
}
