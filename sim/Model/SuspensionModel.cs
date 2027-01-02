using System;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Model;

/// <summary>
/// The four corners (PHYSICS_MODEL §4.3 steps 3-4): spring, bump stop, damper and anti-roll bar between the body and the road,
/// without wheel mass. Gives the load on each tyre. Cars with wheel mass use <see cref="WheelMassModel"/> instead.
/// </summary>
internal static class SuspensionModel
{
    public static void Loads(CarSpec sp, StepWork w, StepDiagnostics d)
    {
        double[] delta = w.Delta, deltaDot = w.DeltaDot, fn = w.Load;
        for (int i = 0; i < 4; i++)
        {
            var n = w.Normal[i];
            delta[i] = sp.Corners[i].DesignCompressionM + n.Z * (d.GroundHeight[i] - w.P[i].Z);
            deltaDot[i] = -w.VP[i].Dot(n);
            // Steering pushes the inner front wheel down and lifts the outer one: how a kart takes the load off its inner rear
            // wheel, which it must to turn on a solid axle (§7.19). Skipped at zero, so every other car is unchanged bitwise.
            if (i < 2 && sp.SteerJackingArmM != 0) delta[i] += (i == 0 ? 1 : -1) * sp.SteerJackingArmM * Math.Sin(w.WheelAngle[i]);
        }

        double rollF = sp.ArbFrontNPerM * (delta[0] - delta[1]), rollR = sp.ArbRearNPerM * (delta[2] - delta[3]);
        for (int i = 0; i < 4; i++)
        {
            var c = sp.Corners[i];
            double arb = i switch { 0 => rollF, 1 => -rollF, 2 => rollR, _ => -rollR };
            double fk = c.SpringForce(delta[i]);
            w.SpringLoad[i] = fk + arb;
            if (delta[i] <= 0) { fn[i] = 0; d.Contact[i] = false; }
            else
            {
                fn[i] = Math.Max(0, fk + c.DamperForce(deltaDot[i]) + arb);
                d.Contact[i] = fn[i] > 0;
            }
            d.Compression[i] = delta[i]; d.CompressionRate[i] = deltaDot[i]; d.NormalLoad[i] = fn[i];
            d.WheelTravel[i] = delta[i] - c.DesignCompressionM; d.WheelTravelRate[i] = deltaDot[i]; d.SuspensionLoad[i] = fn[i];   // rigid tyre
        }
    }
}
