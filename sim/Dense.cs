using System;
using System.Collections.Generic;

namespace Mx5.Sim;

/// <summary>Tiny dense linear algebra for the implicit wheel blocks (at most 5x5). Fixed operation order (determinism, §2.6).
/// Results live in the caller's <see cref="Scratch"/>.</summary>
public static class Dense
{
    public static double[,] Mul(Scratch w, double[,] a, double[,] b)
    {
        int n = a.GetLength(0), m = a.GetLength(1), p = b.GetLength(1);
        if (b.GetLength(0) != m) throw new ArgumentException("shape");
        var r = w.Matrix(n, p);
        for (int i = 0; i < n; i++)
            for (int j = 0; j < p; j++)
            {
                double s = 0;
                for (int k = 0; k < m; k++) s += a[i, k] * b[k, j];
                r[i, j] = s;
            }
        return r;
    }

    public static double[] Mul(Scratch w, double[,] a, double[] x)
    {
        int n = a.GetLength(0), m = a.GetLength(1);
        var r = w.Vector(n);
        for (int i = 0; i < n; i++)
        {
            double s = 0;
            for (int k = 0; k < m; k++) s += a[i, k] * x[k];
            r[i] = s;
        }
        return r;
    }

    public static double[,] T(Scratch w, double[,] a)
    {
        int n = a.GetLength(0), m = a.GetLength(1);
        var r = w.Matrix(m, n);
        for (int i = 0; i < n; i++)
            for (int j = 0; j < m; j++) r[j, i] = a[i, j];
        return r;
    }

    /// <summary>
    /// Solves A x = b by Gaussian elimination in fixed order (no pivoting, PHYSICS_MODEL §2.2.1 item 1)
    /// and returns the smallest absolute pivot. A and b are not modified.
    /// </summary>
    public static double[] SolveFixedOrder(Scratch w, double[,] a, double[] b, out double minPivot)
    {
        int n = b.Length;
        var m = w.Copy(a);
        var x = w.Copy(b);
        minPivot = double.PositiveInfinity;
        for (int k = 0; k < n; k++)
        {
            double piv = m[k, k];
            minPivot = Math.Min(minPivot, Math.Abs(piv));
            if (piv == 0) { minPivot = 0; return x; }
            for (int i = k + 1; i < n; i++)
            {
                double f = m[i, k] / piv;
                if (f == 0) continue;
                for (int j = k; j < n; j++) m[i, j] -= f * m[k, j];
                x[i] -= f * x[k];
            }
        }
        for (int k = n - 1; k >= 0; k--)
        {
            double s = x[k];
            for (int j = k + 1; j < n; j++) s -= m[k, j] * x[j];
            x[k] = s / m[k, k];
        }
        return x;
    }

    /// <summary>Solves a symmetric positive-definite system (Gauss with partial pivoting; deterministic).</summary>
    public static double[] Solve(Scratch w, double[,] a, double[] b)
    {
        int n = b.Length;
        var m = w.Copy(a);
        var x = w.Copy(b);
        for (int k = 0; k < n; k++)
        {
            int p = k;
            for (int i = k + 1; i < n; i++) if (Math.Abs(m[i, k]) > Math.Abs(m[p, k])) p = i;
            if (p != k)
            {
                for (int j = 0; j < n; j++) (m[k, j], m[p, j]) = (m[p, j], m[k, j]);
                (x[k], x[p]) = (x[p], x[k]);
            }
            double piv = m[k, k];
            if (piv == 0) throw new InvalidOperationException("Singular system.");
            for (int i = k + 1; i < n; i++)
            {
                double f = m[i, k] / piv;
                for (int j = k; j < n; j++) m[i, j] -= f * m[k, j];
                x[i] -= f * x[k];
            }
        }
        for (int k = n - 1; k >= 0; k--)
        {
            double s = x[k];
            for (int j = k + 1; j < n; j++) s -= m[k, j] * x[j];
            x[k] = s / m[k, k];
        }
        return x;
    }

    public static double[,] Inverse(Scratch w, double[,] a)
    {
        int n = a.GetLength(0);
        var r = w.Matrix(n, n);
        for (int j = 0; j < n; j++)
        {
            var e = w.Vector(n);
            e[j] = 1;
            var c = Solve(w, a, e);
            for (int i = 0; i < n; i++) r[i, j] = c[i];
        }
        return r;
    }

    /// <summary>
    /// Keeps the rows of C (in order) that are linearly independent of earlier ones, and returns a basis N of
    /// the null space of the kept rows (columns of N), so that x = N u satisfies C x = 0. <paramref name="kept"/>
    /// lists the indices of the kept rows and is reused by the next call.
    /// </summary>
    public static double[,] NullSpace(Scratch w, List<double[]> rows, int n, out List<int> kept)
    {
        kept = w.Kept;
        var reduced = w.Reduced;
        var pivots = w.Pivots;
        var free = w.Free;
        kept.Clear(); reduced.Clear(); pivots.Clear(); free.Clear();
        for (int ri = 0; ri < rows.Count; ri++)
        {
            var v = w.Copy(rows[ri]);
            double scale = 0;
            for (int j = 0; j < n; j++) scale = Math.Max(scale, Math.Abs(v[j]));
            for (int k = 0; k < reduced.Count; k++)
            {
                double f = v[pivots[k]];
                if (f != 0) for (int j = 0; j < n; j++) v[j] -= f * reduced[k][j];
            }
            int p = -1;
            double best = 1e-12 * Math.Max(scale, 1e-300);
            for (int j = 0; j < n; j++) if (Math.Abs(v[j]) > best) { best = Math.Abs(v[j]); p = j; }
            if (p < 0) continue; // dependent on earlier rows
            double pv = v[p];
            for (int j = 0; j < n; j++) v[j] /= pv;
            for (int k = 0; k < reduced.Count; k++)
            {
                double f = reduced[k][p];
                if (f != 0) for (int j = 0; j < n; j++) reduced[k][j] -= f * v[j];
            }
            reduced.Add(v);
            pivots.Add(p);
            kept.Add(ri);
        }
        for (int j = 0; j < n; j++) if (!pivots.Contains(j)) free.Add(j);
        var nmat = w.Matrix(n, free.Count);
        for (int c = 0; c < free.Count; c++)
        {
            int f = free[c];
            nmat[f, c] = 1;
            for (int k = 0; k < reduced.Count; k++) nmat[pivots[k], c] = -reduced[k][f];
        }
        return nmat;
    }
}
