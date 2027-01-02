using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;

namespace Mx5.Sim.Parameters;

/// <summary>Where a wheel is in the body, counted from where it stands at rest, and how that changes per metre up. [m, rad]</summary>
public struct WheelPose
{
    /// <summary>Centre of the wheel: way outward (away from the middle of the car) and forward, with the slopes and how they change.</summary>
    public double Out, OutSlope, OutCurve, Forward, ForwardSlope, ForwardCurve;
    /// <summary>Change of camber (setup sign, top outward +) and of toe-in.</summary>
    public double Camber, CamberSlope, ToeIn, ToeInSlope;
    /// <summary>Turn of the hub carrier seen from the side, top forward +, per metre up. The brake's torque pushes through it.</summary>
    public double NoseDownSlope;
}

/// <summary>
/// The way the suspension leads one wheel as it goes up and down (PHYSICS_MODEL §7.20): a table by height with a smooth curve through it
/// (cubic spline, so slope and curvature have no jumps). Beyond the ends of the table it goes on in a straight line.
/// </summary>
public sealed class WheelPath
{
    private const int Channels = 5;   // out, forward, camber, toe-in, nose-down

    private readonly double[][] _rows;
    private readonly double _first, _step;
    private readonly int _pieces;
    /// <summary>For each piece and channel: value, slope, half the curvature and a sixth of its change, at the piece's lower end.</summary>
    private readonly double[] _c;

    /// <summary>Height at which the car stands: from the edge of the wing down to the wheel's centre. [m]</summary>
    public double RestHeightM { get; }

    /// <param name="rows">Height, way outward, way forward, camber, toe-in, nose-down turn; heights falling in equal steps. [m, rad]</param>
    public WheelPath(double[][] rows, double restHeightM)
    {
        _rows = rows;
        RestHeightM = restHeightM;
        int n = rows.Length - 1;
        if (n < 3 || rows.Any(r => r.Length != Channels + 1)) throw new FormatException("A table of wheel movement needs at least four rows of six numbers.");
        _step = (rows[0][0] - rows[n][0]) / n;
        for (int k = 0; k < n; k++)
            if (!(_step > 0) || Math.Abs(rows[k][0] - rows[k + 1][0] - _step) > 1e-9) throw new FormatException("The heights of a table of wheel movement must fall in equal steps.");
        if (!(restHeightM < rows[0][0] && restHeightM > rows[n][0])) throw new FormatException($"The car stands at {restHeightM * 1000:F0} mm, outside the table of its wheel movement.");
        _first = restHeightM - rows[0][0];
        _pieces = n;
        _c = new double[n * Channels * 4];
        for (int c = 0; c < Channels; c++)
        {
            double Y(int k) => rows[k][c + 1];
            // Curvature at the knots. At both ends it goes on as it changes next to them, which is exact for a cubic.
            var m = new double[n + 1];
            double Bend(int k) => 6 * (Y(k - 1) - 2 * Y(k) + Y(k + 1)) / (_step * _step);
            m[1] = Bend(1) / 6; m[n - 1] = Bend(n - 1) / 6;
            var d = new double[n + 1];
            var b = new double[n + 1];
            b[1] = m[1];
            for (int k = 2; k < n - 1; k++) { d[k] = 1 / (4 - d[k - 1]); b[k] = (Bend(k) - b[k - 1]) * d[k]; }
            for (int k = n - 2; k > 1; k--) m[k] = b[k] - d[k] * m[k + 1];
            m[0] = 2 * m[1] - m[2]; m[n] = 2 * m[n - 1] - m[n - 2];
            for (int k = 0; k < n; k++)
            {
                int j = (k * Channels + c) * 4;
                _c[j] = Y(k); _c[j + 1] = (Y(k + 1) - Y(k)) / _step - _step * (2 * m[k] + m[k + 1]) / 6;
                _c[j + 2] = m[k] / 2; _c[j + 3] = (m[k + 1] - m[k]) / (6 * _step);
            }
            double rest = Value(c, 0);
            for (int k = 0; k < n; k++) _c[(k * Channels + c) * 4] -= rest;
        }
    }

    /// <summary>
    /// For a car whose suspension geometry is not known: straight up and down, bent just so that the roll centre stays on the road under the
    /// middle of the car (§7.16.1). No change of camber or toe, no anti-dive.
    /// </summary>
    public static WheelPath Straight(double trackM) =>
        new([.. Enumerable.Range(0, 4).Select(k => 1.5 - k).Select(z => new[] { z, -z * z / trackM, 0, 0, 0, 0 })], 0);

    /// <summary>The same wheel in a car that stands <paramref name="byM"/> higher on its springs.</summary>
    public WheelPath Raised(double byM) => byM == 0 ? this : new(_rows, RestHeightM + byM);

    private double Value(int channel, double travel)
    {
        var (k, u) = Piece(travel);
        int j = (k * Channels + channel) * 4;
        return _c[j] + u * (_c[j + 1] + u * (_c[j + 2] + u * _c[j + 3]));
    }

    private (int Piece, double Into) Piece(double travel)
    {
        double u = travel - _first;
        int k = Math.Clamp((int)(u / _step), 0, _pieces - 1);
        return (k, u - k * _step);
    }

    /// <summary>The wheel moved up by <paramref name="travelM"/> from rest.</summary>
    public void At(double travelM, out WheelPose p)
    {
        var (k, u) = Piece(travelM);
        double beyond = u < 0 ? u : u > _step ? u - _step : 0;
        u -= beyond;
        int j = k * Channels * 4;
        p.OutSlope = Slope(j, u); p.Out = Level(j, u) + beyond * p.OutSlope;
        p.OutCurve = beyond == 0 ? 2 * _c[j + 2] + 6 * u * _c[j + 3] : 0;
        j += 4;
        p.ForwardSlope = Slope(j, u); p.Forward = Level(j, u) + beyond * p.ForwardSlope;
        p.ForwardCurve = beyond == 0 ? 2 * _c[j + 2] + 6 * u * _c[j + 3] : 0;
        j += 4;
        p.CamberSlope = Slope(j, u); p.Camber = Level(j, u) + beyond * p.CamberSlope;
        j += 4;
        p.ToeInSlope = Slope(j, u); p.ToeIn = Level(j, u) + beyond * p.ToeInSlope;
        p.NoseDownSlope = Slope(j + 4, u);
    }

    private double Level(int j, double u) => _c[j] + u * (_c[j + 1] + u * (_c[j + 2] + u * _c[j + 3]));
    private double Slope(int j, double u) => _c[j + 1] + u * (2 * _c[j + 2] + 3 * u * _c[j + 3]);

    /// <summary>
    /// Height of the roll centre above the road with the car moved down by <paramref name="travelM"/> on both wheels: where the lines square to
    /// the ways of the two contact points meet. The foot of a wheel swings out as its top goes in. [m]
    /// </summary>
    public double RollCentreM(double trackM, double loadedRadiusM, double travelM = 0)
    {
        At(travelM, out var p);
        return (0.5 * trackM + p.Out - loadedRadiusM * p.Camber) * (p.OutSlope - loadedRadiusM * p.CamberSlope);
    }
}

/// <summary>How the wheels of a car move in its body: a file with the tables of both axles in three cases, made by tools/suspension/make_tables.py.</summary>
public sealed class WheelMovement
{
    private readonly IReadOnlyDictionary<string, (double[][] Front, double[][] Rear)> _cases;

    /// <summary>"low", "middle" or "high": which end of the ranges of what is not published.</summary>
    public string Case { get; }
    /// <summary>The cases the file has.</summary>
    public IReadOnlyList<string> Cases => [.. _cases.Keys];
    public WheelPath Front { get; }
    public WheelPath Rear { get; }

    private WheelMovement(IReadOnlyDictionary<string, (double[][] Front, double[][] Rear)> cases, string name, double restFrontM, double restRearM)
    {
        if (!cases.TryGetValue(name, out var t)) throw new FormatException($"Suspension geometry case '{name}' is not one of: {string.Join(", ", cases.Keys)}.");
        _cases = cases;
        Case = name;
        Front = new WheelPath(t.Front, restFrontM);
        Rear = new WheelPath(t.Rear, restRearM);
    }

    public static WheelMovement Load(string path, string name, double restFrontM, double restRearM)
    {
        using var doc = JsonDocument.Parse(File.ReadAllText(path));
        var columns = doc.RootElement.GetProperty("columns").EnumerateArray().Select(c => c.GetString() ?? "").ToArray();
        string[] expected = ["height_mm", "out_mm", "forward_mm", "camber_deg", "toe_in_deg", "nose_down_deg"];
        if (!columns.SequenceEqual(expected)) throw new FormatException($"{path}: the columns must be {string.Join(", ", expected)}.");
        var units = columns.Select(c => c[(c.LastIndexOf('_') + 1)..]).ToArray();
        double[][] Table(JsonElement e) => [.. e.EnumerateArray().Select(r => r.EnumerateArray().Select((v, k) => Units.ToSi(v.GetDouble(), units[k], columns[k])).ToArray())];
        var tables = doc.RootElement.GetProperty("tables");
        return new(tables.GetProperty("front").EnumerateObject().ToDictionary(c => c.Name, c => (Table(c.Value), Table(tables.GetProperty("rear").GetProperty(c.Name)))), name, restFrontM, restRearM);
    }

    /// <summary>The same car with another case of what is not published.</summary>
    public WheelMovement As(string name) => new(_cases, name, Front.RestHeightM, Rear.RestHeightM);

    /// <summary>The same suspension under a car that stands higher on its springs by these amounts. [m]</summary>
    public WheelMovement Raised(double frontM, double rearM) => new(_cases, Case, Front.RestHeightM + frontM, Rear.RestHeightM + rearM);
}
