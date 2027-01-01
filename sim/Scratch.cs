using System;
using System.Collections.Generic;

namespace Mx5.Sim;

/// <summary>
/// Reusable work arrays for the substep, so that driving makes no garbage. Arrays come back zeroed, like new ones, and
/// stay valid until <see cref="Reset"/> (start of the next substep). One per vehicle; not thread-safe.
/// </summary>
public sealed class Scratch
{
    private const int MaxDim = 9; // four driven wheels, their slips and the engine

    private sealed class Pool<T>(Func<T> make)
    {
        private readonly List<T> _items = [];
        public int Used;
        public T Next()
        {
            if (Used == _items.Count) _items.Add(make());
            return _items[Used++];
        }
    }

    private readonly Pool<double[]>[] _vectors = new Pool<double[]>[MaxDim + 1];
    private readonly Pool<double[,]>[] _matrices = new Pool<double[,]>[(MaxDim + 1) * (MaxDim + 1)];

    // Lists of Dense.NullSpace; Kept is its result and holds until the next call.
    internal readonly List<double[]> Reduced = [];
    internal readonly List<int> Pivots = [], Free = [], Kept = [];

    public Scratch()
    {
        for (int r = 0; r <= MaxDim; r++)
        {
            int n = r;
            _vectors[n] = new(() => new double[n]);
            for (int c = 0; c <= MaxDim; c++)
            {
                int m = c;
                _matrices[n * (MaxDim + 1) + m] = new(() => new double[n, m]);
            }
        }
    }

    /// <summary>Takes back every array handed out so far.</summary>
    public void Reset()
    {
        foreach (var p in _vectors) p.Used = 0;
        foreach (var p in _matrices) p.Used = 0;
    }

    public double[] Vector(int n)
    {
        var v = _vectors[n].Next();
        Array.Clear(v);
        return v;
    }

    public double[] Copy(double[] source)
    {
        var v = _vectors[source.Length].Next();
        Array.Copy(source, v, v.Length);
        return v;
    }

    public double[,] Matrix(int rows, int cols)
    {
        var m = _matrices[rows * (MaxDim + 1) + cols].Next();
        Array.Clear(m);
        return m;
    }

    public double[,] Copy(double[,] source)
    {
        var m = _matrices[source.GetLength(0) * (MaxDim + 1) + source.GetLength(1)].Next();
        Array.Copy(source, m, m.Length);
        return m;
    }
}
