namespace Mx5.Sim.Tyres;

/// <summary>Lateral slip lag (tyres.md §4.7): sigma dq'/dt = -V_cy - |V_cx| q', exact linearly implicit update.</summary>
public static class TyreLag
{
    /// <summary>q' after one step of <paramref name="dt"/> (relaxation length <paramref name="sigmaM"/>).</summary>
    public static double StepQ(double q, double dt, double vcx, double vcy, double sigmaM)
        => (q - dt * vcy / sigmaM) / (1.0 + dt * System.Math.Abs(vcx) / sigmaM);
}
