using System;
using System.Globalization;
using System.IO;
using System.Text;
using Mx5.Sim.Model;

namespace Mx5.Sim.Headless;

/// <summary>
/// Telemetry CSV: SI units, ISO 8855 axes (PHYSICS_MODEL §1.2: telemetry is data, not display).
/// Header comment lines (#) record the source, the test values in use and the timing. Test-only loads and the
/// anchor are flagged per row (ADR-028).
/// </summary>
public sealed class TelemetryWriter : IDisposable
{
    private static readonly string[] W = ["fl", "fr", "rl", "rr"];
    private readonly TextWriter _out;
    private bool _headerDone;

    public TelemetryWriter(TextWriter output) { _out = output; }

    public static TelemetryWriter ToFile(string path) => new(new StreamWriter(path, false, new UTF8Encoding(false)));

    private void Header(Vehicle v)
    {
        _out.WriteLine($"# MX-5 sim telemetry (SI, ISO 8855 axes: x forward, y left, z up). Source: {v.Spec.Source}");
        _out.WriteLine($"# tick {v.TickDtS:R} s, substep {v.Dt:R} s, N = {v.SubstepsPerTick}; auto_clutch = {v.AutoClutch}");
        _out.WriteLine($"# TEST VALUES in use (not data): {string.Join(" ", v.Spec.TestValuesUsed)}");
        var sb = new StringBuilder("t_s,step,x_m,y_m,z_m,vx_ms,vy_ms,vz_ms,speed_ms,yaw_rad,pitch_rad,roll_rad,p_rads,q_rads,r_rads,ax_ms2,ay_ms2,az_ms2,ax_body_ms2,ay_body_ms2");
        foreach (var w in W)
            sb.Append($",{w}_defl_m,{w}_defl_rate_ms,{w}_fn_n,{w}_fx_n,{w}_fy_n,{w}_mz_nm,{w}_omega_rads,{w}_kappa_lag,{w}_q_lag,{w}_kappa,{w}_alpha_rad,{w}_steer_rad,{w}_brake_nm,{w}_brake_stuck");
        sb.Append(",engine_rads,engine_rpm,engine_torque_nm,throttle_eff,gear,shift_timer_s,clutch_torque_nm,clutch_stuck,lsd_torque_nm,lsd_stuck,limiter_cut,stalled,pivot_guard,shift_shock_j,nc_power_w,test_loads_active,test_anchor_active");
        foreach (var w in W) sb.Append($",{w}_travel_m,{w}_travel_rate_ms,{w}_suspension_n,{w}_tyre_squash_m,{w}_patch_length_m,{w}_camber_rad");
        _out.WriteLine(sb.ToString());
        _headerDone = true;
    }

    public void WriteRow(Vehicle v)
    {
        if (!_headerDone) Header(v);
        var s = v.State;
        var d = v.Diag;
        var ci = CultureInfo.InvariantCulture;
        var sb = new StringBuilder();
        void A(double x) { sb.Append(','); sb.Append(x.ToString("R", ci)); }
        void B(bool b) { sb.Append(','); sb.Append(b ? '1' : '0'); }
        sb.Append(v.SimTimeS.ToString("R", ci)); sb.Append(',').Append(s.StepCount.ToString(ci));
        A(s.PositionE.X); A(s.PositionE.Y); A(s.PositionE.Z);
        A(s.VelocityE.X); A(s.VelocityE.Y); A(s.VelocityE.Z); A(s.VelocityE.Length);
        var (yaw, pitch, roll) = s.OrientationEB.ToEuler();
        A(yaw); A(pitch); A(roll);
        A(s.AngularVelocityB.X); A(s.AngularVelocityB.Y); A(s.AngularVelocityB.Z);
        A(d.AccelerationE.X); A(d.AccelerationE.Y); A(d.AccelerationE.Z);
        var aB = s.OrientationEB.ToMatrix().Transposed() * d.AccelerationE;
        A(aB.X); A(aB.Y);
        for (int i = 0; i < 4; i++)
        {
            A(d.Compression[i]); A(d.CompressionRate[i]); A(d.NormalLoad[i]); A(d.Fx[i]); A(d.Fy[i]); A(d.Mz[i]);
            A(s.WheelSpin[i]); A(s.SlipKappa[i]); A(s.SlipQ[i]); A(d.SlipRatio[i]); A(d.SlipAngle[i]); A(d.SteerAngle[i]);
            A(d.BrakeTorque[i]); B(s.BrakeStuck[i]);
        }
        A(s.EngineSpeed); A(s.EngineSpeed * Units.RadSToRpm); A(d.EngineTorque); A(s.ThrottleEff);
        sb.Append(',').Append(s.Gear.ToString(ci)); A(s.ShiftTimer); A(d.ClutchTorque); B(s.ClutchStuck);
        A(d.LsdTorque); B(s.LsdStuck); B(s.LimiterCut); B(s.Stalled);
        sb.Append(',').Append(s.PivotGuardCount.ToString(ci)); A(d.ShiftShockEnergy); A(d.NonConservativePowerW);
        B(d.TestLoadsActive); B(d.TestAnchorActive);
        for (int i = 0; i < 4; i++) { A(d.WheelTravel[i]); A(d.WheelTravelRate[i]); A(d.SuspensionLoad[i]); A(d.TyreSquash[i]); A(d.ContactPatchLength[i]); A(d.Camber[i]); }
        _out.WriteLine(sb.ToString());
    }

    public void Dispose() => _out.Dispose();
}
