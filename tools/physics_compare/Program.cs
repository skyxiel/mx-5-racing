// Two physics builds compared; run by compare.sh. `hash <repo>`: one line per car and case, equal lines = bit-identical.
// `spec <repo>`: every value of every car. `speed <repo> [cars]`: microseconds per substep, best of 12.
using System.Diagnostics;
using Mx5.Sim; using Mx5.Sim.Crash; using Mx5.Sim.Garage; using Mx5.Sim.Headless; using Mx5.Sim.Model;
using Mx5.Sim.Parameters; using Mx5.Sim.Powertrain; using Mx5.Sim.Road; using Mx5.Sim.Surface; using Mx5.Sim.Tyres;

string root = args[1];
var settings = SimSettings.LoadDefault(root);
var table = SurfaceTable.LoadDefault(root);
var tyreData = TyreConditionData.LoadDefault(root);
var bases = GarageService.LoadDefault(root).Bases.Select(b => b.Id).ToArray();

if (args[0] == "speed")
{
    foreach (var id in args.Length > 2 ? args[2..] : ["cup_2026"])
    {
        var spec = RoadTestSuite.SpecFor(id, root);
        foreach (bool full in new[] { false, true })
        {
            double best = double.MaxValue;
            for (int rep = 0; rep < 12; rep++)
            {
                var v = Make(spec, full, 1);
                v.Reset(0, 0, 0, 25, 3);
                var sw = Stopwatch.StartNew();
                for (int k = 0; k < 240 * 20; k++)
                    v.Tick(new DriverInputs { SteerCmd = 0.08 * Math.Sin(k / 200.0), Throttle = k % 960 < 700 ? 0.6 : 0, Brake = k % 960 < 800 ? 0 : 0.4 });
                best = Math.Min(best, sw.Elapsed.TotalMicroseconds / (240 * 20 * v.SubstepsPerTick));
            }
            Console.WriteLine($"{id} {(full ? "full" : "plain")} {best:F4}");
        }
    }
    return;
}

if (args[0] == "spec") { var b = new System.Text.StringBuilder(); foreach (var id in bases) Dump.Of(RoadTestSuite.SpecFor(id, root), id, b); Console.Write(b); return; }

var jobs = bases.SelectMany(b => Enumerable.Range(0, 9).Select(c => (b, c))).ToArray();
var lines = new string[jobs.Length];
Parallel.For(0, jobs.Length, j => lines[j] = Case(jobs[j].b, jobs[j].c));
foreach (var l in lines) Console.WriteLine(l);

Vehicle Make(CarSpec spec, bool full, int seed)
{
    var v = new Vehicle(spec, settings) { AutoClutch = true };
    if (!full) return v;
    v.Surfaces = SurfaceLayer.Uniform(table, new[] { "asphalt", "gravel", "grass" }[seed % 3]);
    v.Conditions = new TyreConditions(tyreData, "tyres.cup_slick_h", null, wetness: seed % 2 == 0 ? 0.5 : 0) { WearRate = 5 };
    v.Fuel = new FuelTank(FuelData.LoadDefault("cup", root)) { Rate = 20 };
    v.Damage = new CrashDamage(CrashData.LoadDefault(root), 1);
    v.Damage.Dent(0, 0, 0.3); v.Damage.Dent(1, 0, 0.25); v.Damage.Dent(0, 1, 0.3);
    return v;
}

string Case(string id, int c)
{
    var spec = RoadTestSuite.SpecFor(id, root);
    if (c == 5) spec = spec with { Drivetrain = spec.Drivetrain with { DiffType = DiffType.Spool }, AckermannFraction = 0.6, InnerWheelLockRad = 0.45, ToeRad = [0.002, 0.001, -0.001, 0.003], HandbrakeTorqueMaxNm = 1500, AbsEnabled = true };
    if (c == 6) spec = spec with { Drivetrain = spec.Drivetrain with { Layout = DriveLayout.All, FrontLsdPreloadNm = 40, FrontLsdLocking = 0.2, CentrePreloadNm = 60, CentreLocking = 0.3 }, EbdEnabled = true, HandbrakeTorqueMaxNm = 1200, Aero = spec.Aero with { LiftAreaFrontM2 = 0.5, LiftAreaRearM2 = 0.8, DragHeightAboveCgM = 0.1 } };
    var v = Make(spec, c is 1 or 2 or 3, c);
    v.AutoClutch = c != 4;
    if (c == 7) v.HorizontalTyreForces = false;
    if (c == 8) v.AirShare = 0.7;
    var rnd = new Random(1000 + c);
    double speed = c == 4 ? 0 : 8 * (c % 5);
    v.Reset(0, 0, 0.3, speed, speed > 0 ? 2 : 0, c == 7 ? 0.2 : 0);
    var load = c == 7 ? new TestLoads { ForceE = new Vec3(300, 200, -100), MomentB = new Vec3(50, 20, 90), AnchorEnabled = true } : default;
    ulong h = 14695981039346656037UL;
    void A(double x) { h = (h ^ (ulong)BitConverter.DoubleToInt64Bits(x)) * 1099511628211UL; h ^= h >> 29; }
    void V(double[] a) { foreach (var x in a) A(x); }
    void B(bool[] a) { foreach (var x in a) A(x ? 1 : 0); }
    void V3(Vec3 a) { A(a.X); A(a.Y); A(a.Z); }
    var u = new DriverInputs();
    int gears = 0; double steerTo = 0;
    for (int k = 0; k < 240 * 30; k++)
    {
        u.GearUp = u.GearDown = false;
        if (k % 60 == 0)
        {
            steerTo = rnd.NextDouble() < 0.1 ? Math.Sign(rnd.NextDouble() - 0.5) : 0.4 * (rnd.NextDouble() - 0.5);
            double r = rnd.NextDouble();
            u.Throttle = r < 0.65 ? rnd.NextDouble() * 1.2 : 0; u.Brake = r > 0.75 ? rnd.NextDouble() * 1.1 : 0;
            u.Clutch = rnd.NextDouble() < 0.15 ? rnd.NextDouble() * 1.1 : 0; u.Handbrake = rnd.NextDouble() < 0.1 ? rnd.NextDouble() : 0;
            double g = rnd.NextDouble(); u.GearUp = g < 0.25; u.GearDown = g > 0.72;
        }
        u.SteerCmd += 0.05 * (steerTo - u.SteerCmd);
        v.Tick(u, load);
        if (k == 240 * 25) { v.State.VelocityE = Vec3.Zero; v.State.AngularVelocityB = Vec3.Zero; }   // standstill, and the chance of reverse
        if (v.State.Gear < 0) gears++;
        var d = v.Diag;
        V(d.Compression); V(d.CompressionRate); V(d.NormalLoad); B(d.Contact); V(d.GroundHeight); foreach (var n in d.GroundNormal) V3(n);
        foreach (int x in d.Surface) A(x); foreach (int x in d.SurfaceMain) A(x); V(d.SurfaceMuScale); V(d.Fx); V(d.Fy); V(d.Mz); V(d.SlipRatio); V(d.SlipAngle);
        V(d.SteerAngle); V(d.KingpinMoment); A(d.SteeringWheelTorqueNm); V(d.BrakeTorque); B(d.TyreLoadClamped); B(d.EbdLimited); B(d.AbsLimited);
        V3(d.AccelerationE); V3(d.MomentB); A(d.AeroDragN); A(d.EngineTorque); A(d.ClutchTorque); A(d.LsdTorque); A(d.ShiftShockEnergy); A(d.NonConservativePowerW);
        A(d.TestLoadsActive ? 1 : 0); A(d.TestAnchorActive ? 1 : 0); V(v.ContactVx); V(v.ContactVy); A(v.SteeringWheelTorqueTickMeanNm); A(v.DrivenSpeed);
        // The state's own hash changes whenever a version adds a state, so the values that all versions have are hashed one by one.
        var s = v.State;
        V3(s.PositionE); V3(s.VelocityE); V3(s.AngularVelocityB); A(s.OrientationEB.W); A(s.OrientationEB.X); A(s.OrientationEB.Y); A(s.OrientationEB.Z);
        V(s.WheelSpin); V(s.SlipKappa); V(s.SlipQ); A(s.EngineSpeed); A(s.Gear); B(s.BrakeStuck); A(s.PivotGuardCount);
        if (k % 24 == 0) { A(v.MechanicalEnergyJ()); A(v.MechanicalEnergyJ(false)); }
    }
    return $"{id} case {c}: {h:x16} x {v.State.PositionE.X:F2} v {v.State.VelocityE.Length:F2} reverse ticks {gears} stalled {v.State.Stalled} guard {v.State.PivotGuardCount}";
}
static class Dump
{
    public static void Of(object? o, string path, System.Text.StringBuilder b)
    {
        switch (o)
        {
            case null: b.AppendLine(path + " null"); return;
            case double x: b.AppendLine($"{path} {BitConverter.DoubleToInt64Bits(x):x}"); return;
            case string or bool or Enum or int: b.AppendLine($"{path} {o}"); return;
            case Array a: int n = 0; foreach (var e in a) Of(e, $"{path}[{n++}]", b); return;
        }
        foreach (var f in o.GetType().GetFields(System.Reflection.BindingFlags.Instance | System.Reflection.BindingFlags.Public | System.Reflection.BindingFlags.NonPublic).OrderBy(f => f.Name)) Of(f.GetValue(o), path + "." + f.Name, b);
    }
}
