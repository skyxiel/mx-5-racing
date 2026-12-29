using Godot;

namespace Mx5Racing;

/// <summary>
/// Marks the tyres leave behind: a ring of short flat pieces drawn in one go. The oldest make room for new ones, so
/// they last for the drive but never grow without end. Looks only: they change nothing about the grip.
/// </summary>
public partial class TyreMarks : MultiMeshInstance3D
{
    public const int Max = 6000;           // pieces of about 0.4 m: some 600 m of all four wheels
    private const float Step = 0.4f;       // [m] length of a piece
    private const float Lift = 0.06f;      // [m] over the physics ground: just clear of the drawn road and its paint

    private readonly Vector3[] _from = new Vector3[4];
    private readonly bool[] _on = new bool[4], _joined = new bool[4];
    private readonly Vector3[] _dir = new Vector3[4];
    private readonly float[] _still = new float[4];
    private int _next;
    /// <summary>Pieces laid since the map loaded (self-test).</summary>
    public int Laid { get; private set; }

    public override void _Ready()
    {
        var m = new ArrayMesh();
        var a = new Godot.Collections.Array(); a.Resize((int)Mesh.ArrayType.Max);
        a[(int)Mesh.ArrayType.Vertex] = new Vector3[] { new(-0.5f, 0, -0.5f), new(0.5f, 0, -0.5f), new(0.5f, 0, 0.5f), new(-0.5f, 0, 0.5f) };
        a[(int)Mesh.ArrayType.Normal] = new Vector3[] { Vector3.Up, Vector3.Up, Vector3.Up, Vector3.Up };
        a[(int)Mesh.ArrayType.TexUV] = new Vector2[] { new(0, 0), new(1, 0), new(1, 1), new(0, 1) };
        a[(int)Mesh.ArrayType.Index] = new[] { 0, 1, 2, 0, 2, 3 };
        m.AddSurfaceFromArrays(Mesh.PrimitiveType.Triangles, a);
        m.SurfaceSetMaterial(0, new ShaderMaterial { Shader = GD.Load<Shader>("res://godot/assets/track/tyre_mark.gdshader") });
        Multimesh = new MultiMesh { TransformFormat = MultiMesh.TransformFormatEnum.Transform3D, UseColors = true, Mesh = m, InstanceCount = Max, VisibleInstanceCount = 0 };
        CastShadow = ShadowCastingSetting.Off;
        CustomAabb = new Aabb(new Vector3(-1e4f, -1e3f, -1e4f), new Vector3(2e4f, 2e3f, 2e4f));
    }

    public void Lift4() { for (int i = 0; i < 4; i++) _on[i] = false; }

    /// <summary>Wheel i touches at p on ground with normal up; strength 0 = no mark, 1 = the darkest.</summary>
    public void Put(int i, Vector3 p, Vector3 up, float width, Color col, float strength, float dt)
    {
        if (strength <= 0.02f) { _on[i] = false; return; }
        if (!_on[i]) { _on[i] = true; _joined[i] = false; _from[i] = p; _still[i] = 0; return; }
        var d = p - _from[i];
        d -= up * d.Dot(up);
        float len = d.Length();
        if (len > 5f) { _from[i] = p; return; }               // the car was put somewhere else
        if (len < Step)
        {
            // Spinning on the spot: the patch under the tyre gets darker.
            _still[i] += dt;
            if (_still[i] < 0.15f) return;
            _still[i] = 0;
            Lay(p + up * Lift, new Vector3(up.Y, -up.X, 0).Normalized().Rotated(up, i * 1.3f), up, width, 0.24f, new Color(col, strength * 0.3f));
            return;
        }
        _still[i] = 0;
        // Overlap only as much as the bend needs: enough to close the gap on its outside, no dark tick on a straight.
        var along = d / len;
        float turn = _joined[i] ? _dir[i].AngleTo(along) : 0;
        float lap = Mathf.Min(width * 0.5f * turn, 0.1f);
        Lay((_from[i] + p) / 2 + up * Lift - along * (lap / 2), along, up, width, len + lap, new Color(col, strength));
        _from[i] = p; _dir[i] = along; _joined[i] = true;
    }

    /// <summary>For a replay: puts the pieces in the order they were laid, so that ShowUpTo can take the later ones away.</summary>
    public void Sort()
    {
        Lift4();
        if (Laid < Max || _next == 0) return;
        var old = Multimesh.Buffer;
        int cut = _next * (old.Length / Max);
        var sorted = new float[old.Length];
        System.Array.Copy(old, cut, sorted, 0, old.Length - cut);
        System.Array.Copy(old, 0, sorted, old.Length - cut, cut);
        Multimesh.Buffer = sorted;
        _next = 0;
    }

    /// <summary>Shows the marks as they were when `laid` pieces had been laid. After Sort.</summary>
    public void ShowUpTo(int laid) => Multimesh.VisibleInstanceCount = Mathf.Clamp(laid - Mathf.Max(Laid - Max, 0), 0, Mathf.Min(Laid, Max));

    private void Lay(Vector3 at, Vector3 along, Vector3 up, float width, float len, Color col)
    {
        var side = up.Cross(along).Normalized();
        Multimesh.SetInstanceTransform(_next, new Transform3D(new Basis(side * width, up, along * len), at));
        Multimesh.SetInstanceColor(_next, col);
        _next = (_next + 1) % Max;
        Laid++;
        if (Multimesh.VisibleInstanceCount < Max) Multimesh.VisibleInstanceCount = Mathf.Min(Laid, Max);
    }
}
