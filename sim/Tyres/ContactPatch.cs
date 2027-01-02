using System;
using Mx5.Sim.Parameters;

namespace Mx5.Sim.Tyres;

/// <summary>
/// How a tyre reads the road over its length (PHYSICS_MODEL §7.16.3). A tyre does not follow a kerb at one point: it touches it
/// before the wheel's centre is above it and bridges what is shorter than itself. Two cams, one behind the other, roll over
/// the road (the tandem-cam model, RR-364/365): circles as large as the unloaded tyre, a share of the contact patch length
/// apart. The mean of their heights is the height of the road for the tyre, and the line through them its slope.
/// <para>
/// The cams stand upright, one behind the other on a level line below the wheel's centre, and the road is given as its height above that line.
/// On a plain slope s they stand higher than the road below the wheel's centre, by R (sqrt(1 + s²) - 1), as every round wheel does: who
/// uses the height has to reckon with a round wheel as well. Between two samples the road is a straight line, and each cam may touch it there.
/// </para>
/// </summary>
public sealed class ContactPatch
{
    /// <summary>A cam reaches as far as this share of its radius, where it is 0.4 radii above its lowest point. Higher steps hit the tyre's face, which this model does not describe.</summary>
    private const double ReachShare = 0.8;

    private readonly double[] _dropFront, _dropRear, _offset;

    /// <summary>Radius of the cams: the unloaded tyre. [m]</summary>
    public double RadiusM { get; }
    /// <summary>Distance between the two cams. [m]</summary>
    public double CamSpacingM { get; }
    /// <summary>Distance between two samples. [m]</summary>
    public double StepM { get; }
    /// <summary>Number of samples, evenly spaced about the middle of the patch.</summary>
    public int Count => _offset.Length;
    /// <summary>The furthest sample from the middle. [m]</summary>
    public double ReachM => _offset[^1];
    /// <summary>Where sample <paramref name="j"/> lies along the wheel's heading, + ahead. [m]</summary>
    public double OffsetM(int j) => _offset[j];

    /// <param name="radiusM">Unloaded tyre radius.</param>
    /// <param name="camSpacingM">Distance between the cams.</param>
    /// <param name="stepM">Distance between the samples.</param>
    public ContactPatch(double radiusM, double camSpacingM, double stepM)
    {
        if (!(radiusM > 0 && camSpacingM > 0 && stepM > 0)) throw new ArgumentException("Cam radius, cam spacing and sample step must be positive.");
        RadiusM = radiusM; CamSpacingM = camSpacingM; StepM = stepM;
        double reach = ReachShare * radiusM;
        int half = (int)Math.Ceiling((0.5 * camSpacingM + reach) / stepM);
        _offset = new double[2 * half + 1];
        _dropFront = new double[_offset.Length];
        _dropRear = new double[_offset.Length];
        for (int j = 0; j < _offset.Length; j++)
        {
            _offset[j] = (j - half) * stepM;
            _dropFront[j] = Drop(_offset[j] - 0.5 * camSpacingM);
            _dropRear[j] = Drop(_offset[j] + 0.5 * camSpacingM);
        }

        double Drop(double x) => Math.Abs(x) > reach ? double.PositiveInfinity : radiusM - Math.Sqrt(radiusM * radiusM - x * x);
    }

    /// <summary>The patch of a tyre at its resting load.</summary>
    public static ContactPatch For(TyreSpec tyre, double restLoadN, SimSettings settings) =>
        new(tyre.UnloadedRadiusM, settings.ContactPatchCamSpacing * 2 * HalfLengthM(restLoadN, tyre.ContactPressurePa, tyre.WidthM), settings.ContactPatchSampleStepM);

    /// <summary>Half the length of a contact patch with evenly spread pressure: a = F_N / (2 p w) (tyres.md §4.6). [m]</summary>
    public static double HalfLengthM(double loadN, double contactPressurePa, double widthM) => loadN / (2.0 * contactPressurePa * widthM);

    /// <summary>
    /// Height and slope of the road as the tyre reads it. <paramref name="road"/>: height of the road above a level line below the
    /// wheel's centre at every sample, rear to front. [m], [-]
    /// </summary>
    public (double Height, double Slope) Read(ReadOnlySpan<double> road)
    {
        double front = CamHeight(road, _dropFront, 0.5 * CamSpacingM), rear = CamHeight(road, _dropRear, -0.5 * CamSpacingM);
        return (0.5 * (front + rear), (front - rear) / CamSpacingM);
    }

    /// <summary>Height of a cam's lowest point when it rests on the road.</summary>
    private double CamHeight(ReadOnlySpan<double> road, double[] drop, double centre)
    {
        int best = 0;
        double z = double.NegativeInfinity;
        for (int j = 0; j < drop.Length; j++)
        {
            double v = road[j] - drop[j];
            if (v > z) { z = v; best = j; }
        }
        // The highest sample is beside the place where the cam touches.
        if (best > 0) z = Math.Max(z, Between(road, best - 1, centre));
        if (best < drop.Length - 1) z = Math.Max(z, Between(road, best, centre));
        return z;
    }

    /// <summary>A circle on the straight line from sample j to j+1: it touches where its own slope equals the line's.</summary>
    private double Between(ReadOnlySpan<double> road, int j, double centre)
    {
        double slope = (road[j + 1] - road[j]) / StepM, h = Math.Sqrt(1 + slope * slope);
        double touch = RadiusM * slope / h, from = _offset[j] - centre;
        return touch > from && touch < from + StepM ? road[j] - slope * from + RadiusM * (h - 1) : double.NegativeInfinity;
    }
}
