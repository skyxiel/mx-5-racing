namespace Mx5.Sim.Tyres;

/// <summary>Lateral slip lag (tyres.md §4.7): sigma dq'/dt = -V_cy - |V_cx| q'. Linear, and it does not depend on the wheel's speed, so it is solved on its own.</summary>
public static class TyreLag
{
    /// <summary>q' after one step of <paramref name="dt"/> (relaxation length <paramref name="sigmaM"/>). <paramref name="theta"/>: weight of
    /// the step's end, as in the wheel blocks (PHYSICS_MODEL §2.2.1 item 1).</summary>
    public static double StepQ(double q, double dt, double vcx, double vcy, double sigmaM, double theta)
    {
        double x = dt * System.Math.Abs(vcx) / sigmaM;
        return (q * (1.0 - (1.0 - theta) * x) - dt * vcy / sigmaM) / (1.0 + theta * x);
    }
}
