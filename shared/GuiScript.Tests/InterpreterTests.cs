using GuiScript;

namespace GuiScript.Tests;

public class InterpreterTests
{
    private sealed class Host : IScriptHost
    {
        public List<string> Calls { get; } = new();
        public List<int> Waits { get; } = new();

        public void Execute(string command, IReadOnlyList<object> args) =>
            Calls.Add(command + " " + string.Join("|", args.Select(a => a is double d ? d.ToString(System.Globalization.CultureInfo.InvariantCulture) : a.ToString())));

        public Task WaitAsync(int milliseconds, CancellationToken cancel)
        {
            Waits.Add(milliseconds);
            return Task.CompletedTask;
        }
    }

    private static ValidationContext Context() => new()
    {
        Devices = { ["mixer1"] = Protocols.Tcp, ["light1"] = Protocols.ArtNet, ["relay"] = Protocols.Gpio },
        Pages = { "main", "scene2" },
        ContextVariables = { ["value"] = ScriptType.Number, ["ch"] = ScriptType.Number },
    };

    private static async Task<Host> Run(string source, double value = 0.5)
    {
        var host = new Host();
        await new Interpreter(Context()).RunAsync(source,
            new Dictionary<string, object> { ["value"] = value, ["ch"] = 3.0 }, host);
        return host;
    }

    [Fact]
    public async Task SetsVariablesAndSendsText()
    {
        var host = await Run("set $level = round(scale($value, 0, 1, 0, 255))\nsend mixer1 \"VOL CH$ch $level\\n\"", 0.5);
        Assert.Equal(new[] { "send mixer1|VOL CH3 128\n" }, host.Calls);
    }

    [Fact]
    public async Task IfElifElsePicksOneBranch()
    {
        const string script = "if $value > 0.8\n log \"high\"\nelif $value > 0.2\n log \"mid\"\nelse\n log \"low\"\nend";
        Assert.Equal(new[] { "log high" }, (await Run(script, 0.9)).Calls);
        Assert.Equal(new[] { "log mid" }, (await Run(script, 0.5)).Calls);
        Assert.Equal(new[] { "log low" }, (await Run(script, 0.0)).Calls);
    }

    [Fact]
    public async Task RepeatAndWait()
    {
        var host = await Run("repeat 3\n gpio relay 1 on\n wait 200\nend");
        Assert.Equal(3, host.Calls.Count);
        Assert.Equal(new[] { 200, 200, 200 }, host.Waits);
    }

    [Fact]
    public async Task PageAndQuitReachTheHost()
    {
        var host = await Run("page \"scene2\"\nquit");
        Assert.Equal(new[] { "page scene2", "quit " }, host.Calls);
    }

    [Fact]
    public async Task ValueOutOfRangeStopsTheScript()
    {
        var ex = await Assert.ThrowsAsync<ScriptRuntimeException>(() => Run("dmx light1 1 ($value * 300)", 1.0));
        Assert.Contains("must be from 0 to 255", ex.Message);
    }

    [Fact]
    public async Task FractionalValueForWholeNumberIsRejected()
    {
        await Assert.ThrowsAsync<ScriptRuntimeException>(() => Run("dmx light1 1 ($value * 10)", 0.55));
    }

    [Fact]
    public async Task DivisionByZeroAtRunTime()
    {
        await Assert.ThrowsAsync<ScriptRuntimeException>(() => Run("set $x = 1 / ($value - 0.5)\nlog $x"));
    }

    [Fact]
    public async Task ScriptWithErrorsIsNotRun()
    {
        var host = new Host();
        await Assert.ThrowsAsync<ScriptRuntimeException>(() => new Interpreter(Context())
            .RunAsync("sned mixer1 \"x\"", new Dictionary<string, object>(), host));
        Assert.Empty(host.Calls);
    }

    [Fact]
    public async Task NestedRepeatsAreCapped()
    {
        var script = "repeat 1000\n repeat 1000\n  log 1\n end\nend";
        await Assert.ThrowsAsync<ScriptRuntimeException>(() => Run(script));
    }

    [Fact]
    public async Task AndOrNotAndStrings()
    {
        var host = await Run("if $value > 0.1 and not ($value > 0.9)\n log (\"CH\" + $ch)\nend\nlog (str(num(\"1.5\") + 1))");
        Assert.Equal(new[] { "log CH3", "log 2.5" }, host.Calls);
    }
}
