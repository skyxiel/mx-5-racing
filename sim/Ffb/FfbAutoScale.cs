using System;

namespace Mx5.Sim.Ffb;

/// <summary>
/// Measures how hard a car really pulls on its steering wheel while it is driven, for the Auto button: the strongest scale
/// that does not clip, apart from the odd kerb or hit (1 part in 500 of the time at speed). A histogram, so it never allocates.
/// </summary>
public sealed class FfbAutoScale
{
    /// <summary>Driving at speed needed before the figure means anything. [s]</summary>
    public const double NeededS = 60;
    private const double BinNm = 0.25, MinSpeedMs = 8, Share = 0.998;
    private readonly int[] _bins = new int[800];
    private int _count;
    private double _seconds;

    /// <summary>0..1: how much of the needed driving is done.</summary>
    public double Progress => Math.Min(1, _seconds / NeededS);

    public void Clear() { Array.Clear(_bins); _count = 0; _seconds = 0; }

    public void Add(double rimTorqueNm, double speedMs, double dt)
    {
        if (!double.IsFinite(rimTorqueNm) || speedMs < MinSpeedMs) return;
        _bins[Math.Min(_bins.Length - 1, (int)(Math.Abs(rimTorqueNm) / BinNm))]++;
        _count++;
        _seconds += dt;
    }

    /// <summary>Rim torque that only the hardest moments pass [N m]; 0 while there is too little driving.</summary>
    public double PeakNm()
    {
        if (Progress < 1) return 0;
        long want = (long)Math.Ceiling(Share * _count), sum = 0;
        for (int i = 0; i < _bins.Length; i++) if ((sum += _bins[i]) >= want) return (i + 1) * BinNm;
        return 0;
    }
}
