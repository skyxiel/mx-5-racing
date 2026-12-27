using System;
using System.Collections.Generic;
using System.IO;
using System.Text.Json;
using Mx5.Sim.Parameters;
using Mx5.Sim.Tyres;

namespace Mx5.Sim.Surface;

/// <summary>One ground surface (PHYSICS_MODEL §4.6): tyre modifiers plus a roughness layer. SI units.</summary>
public sealed record SurfaceParams(
    string Name,
    TyreSurface Tyre,
    double RoughnessRmsM,
    double RoughnessWavelengthMinM,
    double RoughnessWavelengthMaxM);

/// <summary>
/// Surface table from <c>config/sim/surfaces.json</c>. Index 0 is always the reference surface (asphalt, identity),
/// which is also the fallback for an unknown name. Pure data, immutable after load.
/// </summary>
public sealed class SurfaceTable
{
    private readonly SurfaceParams[] _p;
    private readonly Roughness?[] _rough;
    private readonly Dictionary<string, int> _index = new(StringComparer.OrdinalIgnoreCase);

    public int Count => _p.Length;
    public SurfaceParams this[int i] => _p[i];
    /// <summary>Default width over which two surfaces are blended at a boundary. [m]</summary>
    public double TransitionWidthM { get; }
    public string SourcePath { get; }

    public SurfaceTable(IReadOnlyList<SurfaceParams> surfaces, double transitionWidthM, string source = "(in memory)")
    {
        if (surfaces.Count == 0 || surfaces[0].Tyre != TyreSurface.Reference || surfaces[0].RoughnessRmsM != 0)
            throw new ArgumentException("surface 0 must be the reference surface (identity tyre modifiers, no roughness)");
        if (!(transitionWidthM >= 0)) throw new ArgumentException("transition width must be >= 0");
        _p = [.. surfaces];
        _rough = new Roughness?[_p.Length];
        for (int i = 0; i < _p.Length; i++)
        {
            var p = _p[i];
            Validate(p);
            if (!_index.TryAdd(p.Name, i)) throw new ArgumentException($"duplicate surface name {p.Name}");
            if (p.RoughnessRmsM > 0) _rough[i] = new Roughness(p.RoughnessRmsM, p.RoughnessWavelengthMinM, p.RoughnessWavelengthMaxM, seed: i);
        }
        TransitionWidthM = transitionWidthM;
        SourcePath = source;
    }

    private static void Validate(SurfaceParams p)
    {
        var t = p.Tyre;
        if (!(t.MuScale > 0) || !(t.StiffnessScale > 0) || !(t.PeakSlipScale > 0) || !(t.RollingResistanceExtra >= 0) || !(t.Looseness is >= 0 and <= 1))
            throw new ArgumentException($"surface {p.Name}: scales must be > 0, extra rolling resistance >= 0 and looseness in [0, 1]");
        foreach (double r in new[] { t.SlidingRatioX, t.SlidingRatioY })
            if (!double.IsNaN(r) && !(r > 0 && r < 1))
                throw new ArgumentException($"surface {p.Name}: sliding ratio must be in (0, 1) (tyres.md §4.4), got {r}");
        if (p.RoughnessRmsM < 0 || (p.RoughnessRmsM > 0 && !(p.RoughnessWavelengthMinM > 0 && p.RoughnessWavelengthMaxM >= p.RoughnessWavelengthMinM)))
            throw new ArgumentException($"surface {p.Name}: bad roughness parameters");
    }

    /// <summary>Index of a surface name; unknown names (and null) fall back to 0, the reference surface.</summary>
    public int IndexOf(string? name) => name != null && _index.TryGetValue(name, out int i) ? i : 0;
    public bool Contains(string name) => _index.ContainsKey(name);

    /// <summary>
    /// Checks the MF curvature factor E stays below 1 (single-peak curve, tyres.md §4.4) for every surface and every
    /// pairwise blend, over the tyre's load range. Throws on failure; the table is rejected, never clamped.
    /// </summary>
    public void ValidateAgainst(Mx5T1 tyre, int blendSteps = 10)
    {
        double f0 = tyre.Spec.NominalLoadN, fMax = tyre.Spec.LoadClampN;
        for (int a = 0; a < _p.Length; a++)
            for (int b = a; b < _p.Length; b++)
                for (int k = 0; k <= (a == b ? 0 : blendSteps); k++)
                {
                    var mix = SurfaceMix.Pair(a, b, (double)k / blendSteps);
                    var sf = BlendTyre(mix, tyre.Spec.SlidingRatioX, tyre.Spec.SlidingRatioY);
                    for (double fn = 0.1 * f0; fn <= fMax; fn += 0.1 * f0)
                    {
                        var (ex, ey) = tyre.CurvatureFactorsAt(fn, sf);
                        if (!(ex < 1) || !(ey < 1))
                            throw new InvalidDataException($"surfaces {_p[a].Name}/{_p[b].Name} w={mix.W1:F2} F_N={fn:F0} N: E_x={ex:F3}, E_y={ey:F3} (must be < 1)");
                    }
                }
    }

    /// <summary>
    /// Tyre modifiers of a mix: weighted mean of each factor. A NaN sliding-ratio override means "the tyre's own value";
    /// it is replaced by <paramref name="tyreRx"/>/<paramref name="tyreRy"/> before averaging when the mix is not pure.
    /// A pure mix returns the table entry unchanged (bit-exact reference path).
    /// </summary>
    public TyreSurface BlendTyre(in SurfaceMix m, double tyreRx = double.NaN, double tyreRy = double.NaN)
    {
        if (m.N == 1) return _p[m.I0].Tyre;
        double mu = 0, k = 0, ps = 0, rx = 0, ry = 0, rr = 0, loose = 0;
        bool rxNaN = true, ryNaN = true;
        for (int j = 0; j < m.N; j++)
        {
            var t = _p[m.Id(j)].Tyre;
            double w = m.W(j);
            mu += w * t.MuScale; k += w * t.StiffnessScale; ps += w * t.PeakSlipScale; rr += w * t.RollingResistanceExtra; loose += w * t.Looseness;
            rxNaN &= double.IsNaN(t.SlidingRatioX); ryNaN &= double.IsNaN(t.SlidingRatioY);
            rx += w * (double.IsNaN(t.SlidingRatioX) ? tyreRx : t.SlidingRatioX);
            ry += w * (double.IsNaN(t.SlidingRatioY) ? tyreRy : t.SlidingRatioY);
        }
        return new TyreSurface(mu, k, ps, rxNaN ? double.NaN : rx, ryNaN ? double.NaN : ry, rr, loose);
    }

    /// <summary>Roughness height and its gradient at (x, y) for a mix: Σ w_j h_j(x, y). [m], [–]</summary>
    public (double H, double Dx, double Dy) RoughnessAt(in SurfaceMix m, double x, double y)
    {
        double h = 0, dx = 0, dy = 0;
        for (int j = 0; j < m.N; j++)
        {
            var r = _rough[m.Id(j)];
            if (r == null) continue;
            var (hj, dxj, dyj) = r.Eval(x, y);
            double w = m.W(j);
            h += w * hj; dx += w * dxj; dy += w * dyj;
        }
        return (h, dx, dy);
    }

    /// <summary>The same table after rain (PHYSICS_MODEL §7.17): dirt goes towards mud, dry grass towards wet grass, gravel loses a
    /// little. Same names and indices, so surface maps still fit. Asphalt stays the reference: its wet grip depends on the tyre.</summary>
    public SurfaceTable Wet(double wetness, double gravelMu)
    {
        double w = Math.Clamp(wetness, 0, 1);
        if (w == 0) return this;
        SurfaceParams Towards(SurfaceParams a, string name)
        {
            var b = _p[IndexOf(name)];
            double L(double x, double y) => x + w * (y - x);
            // A missing sliding ratio means "the tyre's own"; the wetter ground's takes over from half way.
            double S(double x, double y) => double.IsNaN(x) || double.IsNaN(y) ? (w < 0.5 ? x : y) : L(x, y);
            TyreSurface s = a.Tyre, t = b.Tyre;
            return a with
            {
                Tyre = new TyreSurface(L(s.MuScale, t.MuScale), L(s.StiffnessScale, t.StiffnessScale), L(s.PeakSlipScale, t.PeakSlipScale),
                    S(s.SlidingRatioX, t.SlidingRatioX), S(s.SlidingRatioY, t.SlidingRatioY), L(s.RollingResistanceExtra, t.RollingResistanceExtra), L(s.Looseness, t.Looseness)),
            };
        }
        var list = new List<SurfaceParams>();
        foreach (var p in _p)
            list.Add(p.Name switch
            {
                "dirt" => Towards(p, "mud"),
                "grass" => Towards(p, "grass_wet"),
                "gravel" => p with { Tyre = p.Tyre with { MuScale = p.Tyre.MuScale * (1 + w * (gravelMu - 1)) } },
                _ => p,
            });
        return new SurfaceTable(list, TransitionWidthM, SourcePath);
    }

    // ------------------------------------------------------------------ load --

    public static SurfaceTable LoadDefault(string? start = null) =>
        Load(ParameterDatabase.FindRepoFile(Path.Combine("config", "sim", "surfaces.json"), start));

    /// <summary>Loads the table. Each numeric field is an object with "value" (SI) and "status" (ADR-018).</summary>
    public static SurfaceTable Load(string path)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(path));
        var root = doc.RootElement;
        double V(JsonElement o, string key, double dflt)
        {
            if (!o.TryGetProperty(key, out var e)) return dflt;
            if (e.ValueKind == JsonValueKind.Object) e = e.GetProperty("value");
            return e.ValueKind == JsonValueKind.Null ? double.NaN : e.GetDouble();
        }
        double tw = V(root, "transition_width", 0.3);
        var list = new List<SurfaceParams>();
        foreach (var s in root.GetProperty("surfaces").EnumerateArray())
        {
            string name = s.GetProperty("name").GetString() ?? throw new InvalidDataException("surface without name");
            var tyre = new TyreSurface(
                V(s, "mu_scale", 1.0), V(s, "stiffness_scale", 1.0), V(s, "peak_slip_scale", 1.0),
                V(s, "sliding_ratio_x", double.NaN), V(s, "sliding_ratio_y", double.NaN),
                V(s, "rolling_resistance_extra", 0.0), V(s, "looseness", 0.0));
            list.Add(new SurfaceParams(name, tyre, V(s, "roughness_rms", 0.0),
                V(s, "roughness_wavelength_min", 1.0), V(s, "roughness_wavelength_max", 10.0)));
        }
        return new SurfaceTable(list, tw, path);
    }
}
