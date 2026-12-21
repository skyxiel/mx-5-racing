using System;

namespace Mx5.Sim.Surface;

/// <summary>
/// Deterministic surface roughness height field h(x, y) added to the ground under the tyre (PHYSICS_MODEL §4.6.4).
/// A sum of K plane waves, wavelengths log-spaced over [λ_min, λ_max], directions spread by the golden angle, fixed
/// phases from the seed. Amplitudes follow the ISO 8608 displacement PSD slope n^−2 (variance per wave ∝ λ), scaled
/// so the RMS height equals <c>rms</c>. Pure function of (x, y): repeatable, no state, gradient analytic.
/// It is a stand-in for the class of a surface, not a measured profile.
/// </summary>
public sealed class Roughness
{
    public const int Waves = 8;
    private readonly double[] _a = new double[Waves], _kx = new double[Waves], _ky = new double[Waves], _ph = new double[Waves];
    public double RmsM { get; }

    public Roughness(double rmsM, double lambdaMinM, double lambdaMaxM, int seed)
    {
        RmsM = rmsM;
        double sumVar = 0;
        var lam = new double[Waves];
        for (int k = 0; k < Waves; k++)
        {
            lam[k] = Waves == 1 ? lambdaMinM : lambdaMinM * Math.Pow(lambdaMaxM / lambdaMinM, k / (double)(Waves - 1));
            sumVar += lam[k];
        }
        const double golden = 2.399963229728653; // golden angle [rad]
        for (int k = 0; k < Waves; k++)
        {
            // Variance of a sine of amplitude a is a²/2: a_k² / 2 = rms² · λ_k / Σλ.
            _a[k] = Math.Sqrt(2.0 * rmsM * rmsM * lam[k] / sumVar);
            double dir = (k + 1 + 3 * seed) * golden;
            double kk = 2 * Math.PI / lam[k];
            _kx[k] = kk * Math.Cos(dir); _ky[k] = kk * Math.Sin(dir);
            _ph[k] = ((k * 7 + seed * 13) % 17) / 17.0 * 2 * Math.PI;
        }
    }

    /// <summary>Height [m] and its slopes ∂h/∂x, ∂h/∂y [–].</summary>
    public (double H, double Dx, double Dy) Eval(double x, double y)
    {
        double h = 0, dx = 0, dy = 0;
        for (int k = 0; k < Waves; k++)
        {
            double arg = _kx[k] * x + _ky[k] * y + _ph[k];
            double s = Math.Sin(arg), c = Math.Cos(arg);
            h += _a[k] * s;
            dx += _a[k] * _kx[k] * c;
            dy += _a[k] * _ky[k] * c;
        }
        return (h, dx, dy);
    }
}
