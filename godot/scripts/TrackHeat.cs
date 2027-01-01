using System;
using Godot;
using Mx5.Sim;
using Mx5.Sim.Weather;

namespace Mx5Racing;

/// <summary>The warmth of the ground on this map (<see cref="RoadHeat"/>, ADR-190) for the drive scene's scripts, and what casts shade on it.</summary>
public partial class TrackHeat : RefCounted
{
    public RoadHeat Model { get; } = new(RoadHeatData.LoadDefault(DataPaths.Root)) { Shade = new ShadeMap() };

    public double AirC => Model.AirC;
    public double SunC => Model.SunC;
    public double ShadeC => Model.ShadeC;
    public int ShadeCount => Model.Shade!.Count;

    public void Settle(double hour, double airC, double cloud, double wet, double rain) => Model.Settle(hour, airC, cloud, wet, rain);
    public void Step(double dt, double hour, bool clock, double cloud, double wet, double rain) => Model.Step(dt, hour, clock, cloud, wet, rain);
    public void Shift(double by) => Model.Shift(by);

    /// <summary>Share of the sun that reaches a Godot position, 0..1.</summary>
    public double Lit(Vector3 p) => Model.Lit(-p.Z, -p.X, p.Y);

    /// <summary>Six numbers per tree: Godot position of its foot, radius of the crown, heights of its lower and upper end above the foot. [m]</summary>
    public void AddTrees(float[] rows)
    {
        for (int k = 0; k + 5 < rows.Length; k += 6)
            Model.Shade!.AddCrown(-rows[k + 2], -rows[k], rows[k + 3], rows[k + 1] + rows[k + 4], rows[k + 1] + rows[k + 5]);
    }

    /// <summary>Buildings of a scene file. Without a height there: 6 m. ground has FieldHeightAt.</summary>
    public void AddBuildings(Godot.Collections.Array buildings, Node ground)
    {
        foreach (Godot.Collections.Dictionary b in buildings)
        {
            (double X, double Y)[] o;
            if (b.ContainsKey("p"))
            {
                var a = b["p"].AsGodotArray();
                o = new (double, double)[a.Count];
                for (int i = 0; i < o.Length; i++) { var q = a[i].AsFloat32Array(); o[i] = (q[0], q[1]); }
            }
            else { var r = b["r"].AsFloat32Array(); o = Box(r[0], r[1], Math.Cos(r[2]), Math.Sin(r[2]), r[3] / 2, r[4] / 2); }
            double h = b.ContainsKey("h") ? b["h"].AsDouble() : 0;
            Block(o, ground, h > 2 ? h : 6);
        }
    }

    /// <summary>Walls of the houses in an obstacle field (Vale), all taken as 6 m high.</summary>
    public void AddWalls(ObstacleField field, Node ground)
    {
        foreach (var s in field.Shapes)
            if (s.Tall) Block(Box(s.Cx, s.Cy, s.Ux, s.Uy, s.Hl, s.Hw), ground, 6);
    }

    /// <summary>A roof over the road: its four corners in order (Godot), at the height of its top.</summary>
    public void AddRoof(Vector3 a, Vector3 b, Vector3 c, Vector3 d) =>
        Model.Shade!.AddBlock([(-a.Z, -a.X), (-b.Z, -b.X), (-c.Z, -c.X), (-d.Z, -d.X)], Math.Max(Math.Max(a.Y, b.Y), Math.Max(c.Y, d.Y)));

    private static (double, double)[] Box(double x, double y, double ux, double uy, double hl, double hw) =>
        [(x + ux * hl - uy * hw, y + uy * hl + ux * hw), (x - ux * hl - uy * hw, y - uy * hl + ux * hw), (x - ux * hl + uy * hw, y - uy * hl - ux * hw), (x + ux * hl + uy * hw, y + uy * hl - ux * hw)];

    private void Block((double X, double Y)[] o, Node ground, double h)
    {
        double x = 0, y = 0;
        foreach (var p in o) { x += p.X / o.Length; y += p.Y / o.Length; }
        Model.Shade!.AddBlock(o, ground.Call("FieldHeightAt", new Vector3((float)-y, 0, (float)-x)).AsDouble() + h);
    }
}
