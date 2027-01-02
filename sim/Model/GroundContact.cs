using System;
using Mx5.Sim.Tyres;

namespace Mx5.Sim.Model;

/// <summary>
/// The road under each wheel (PHYSICS_MODEL §4.4, §4.6): where the corner points are, height and normal of the ground there,
/// and the surface as the tyre meets it (material, roughness, water, temperature, a bent wheel). One point per wheel.
/// </summary>
internal static class GroundContact
{
    public static void Find(Vehicle car, StepWork w)
    {
        var s = car.State;
        var sp = car.Spec;
        var d = car.Diag;
        var hurt = w.Hurt;
        Vec3[] P = w.P, vP = w.VP;
        var sfc = w.Surface;
        for (int i = 0; i < 4; i++)
        {
            var r = sp.Corners[i].PositionB;
            P[i] = s.PositionE + w.R * r;
            vP[i] = s.VelocityE + w.R * w.RatesB.Cross(r);
            // §4.4: ground under the corner point; compression measured along the local normal.
            var gs = car.Ground.Sample(P[i].X, P[i].Y, ref s.GroundHint[i]);
            sfc[i] = TyreSurface.Reference;
            if (car.Surfaces != null)
            {
                // §4.6: surface under the corner; roughness adds to the height and tilts the normal (height-field gradient).
                var sc = car.Surfaces.Query(P[i].X, P[i].Y, gs, sp.TyreAt(i));
                sfc[i] = sc.Tyre;
                d.SurfaceMain[i] = MainId(sc.Mix);
                if (sc.HeightOffsetM != 0 || sc.DhDx != 0 || sc.DhDy != 0)
                {
                    double gx = -gs.Normal.X / gs.Normal.Z + sc.DhDx, gy = -gs.Normal.Y / gs.Normal.Z + sc.DhDy;
                    double nn = Math.Sqrt(gx * gx + gy * gy + 1);
                    gs = gs with { Height = gs.Height + sc.HeightOffsetM, Normal = new Vec3(-gx / nn, -gy / nn, 1 / nn) };
                }
            }
            if (car.Conditions != null) sfc[i] = car.Conditions.Apply(i, sfc[i], vP[i].Length, sp.TyreAt(i).RollingResistanceCoeff);
            if (hurt != null && hurt.Bend[i] > 0)
                sfc[i] = sfc[i] with { MuScale = sfc[i].MuScale * hurt.Grip[i], StiffnessScale = sfc[i].StiffnessScale * hurt.Grip[i], RollingResistanceExtra = sfc[i].RollingResistanceExtra + hurt.Drag[i] };
            d.SurfaceMuScale[i] = sfc[i].MuScale;
            w.Normal[i] = gs.Normal;
            d.GroundHeight[i] = gs.Height; d.GroundNormal[i] = gs.Normal; d.Surface[i] = gs.Surface;
        }
    }

    private static int MainId(in Surface.SurfaceMix m)
    {
        int best = m.I0; double bw = m.W0;
        for (int j = 1; j < m.N; j++) if (m.W(j) > bw) { bw = m.W(j); best = m.Id(j); }
        return best;
    }
}
