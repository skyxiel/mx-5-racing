using System;

namespace Mx5.Sim;

/// <summary>3-vector of doubles (PHYSICS_MODEL §1.1: all physics in double).</summary>
public readonly record struct Vec3(double X, double Y, double Z)
{
    public static readonly Vec3 Zero = new(0, 0, 0);
    public static readonly Vec3 UnitX = new(1, 0, 0);
    public static readonly Vec3 UnitY = new(0, 1, 0);
    public static readonly Vec3 UnitZ = new(0, 0, 1);

    public static Vec3 operator +(Vec3 a, Vec3 b) => new(a.X + b.X, a.Y + b.Y, a.Z + b.Z);
    public static Vec3 operator -(Vec3 a, Vec3 b) => new(a.X - b.X, a.Y - b.Y, a.Z - b.Z);
    public static Vec3 operator -(Vec3 a) => new(-a.X, -a.Y, -a.Z);
    public static Vec3 operator *(Vec3 a, double s) => new(a.X * s, a.Y * s, a.Z * s);
    public static Vec3 operator *(double s, Vec3 a) => new(a.X * s, a.Y * s, a.Z * s);
    public static Vec3 operator /(Vec3 a, double s) => new(a.X / s, a.Y / s, a.Z / s);

    public double Dot(Vec3 b) => X * b.X + Y * b.Y + Z * b.Z;
    public Vec3 Cross(Vec3 b) => new(Y * b.Z - Z * b.Y, Z * b.X - X * b.Z, X * b.Y - Y * b.X);
    public double Length => Math.Sqrt(X * X + Y * Y + Z * Z);
    public Vec3 Normalized() => this / Length;

    public double this[int i] => i switch { 0 => X, 1 => Y, 2 => Z, _ => throw new IndexOutOfRangeException() };
    public override string ToString() => $"({X:G6}, {Y:G6}, {Z:G6})";
}

/// <summary>Row-major 3x3 matrix.</summary>
public readonly record struct Mat3(
    double M00, double M01, double M02,
    double M10, double M11, double M12,
    double M20, double M21, double M22)
{
    public static readonly Mat3 Identity = new(1, 0, 0, 0, 1, 0, 0, 0, 1);

    public static Mat3 Diagonal(double a, double b, double c) => new(a, 0, 0, 0, b, 0, 0, 0, c);

    public static Vec3 operator *(Mat3 m, Vec3 v) => new(
        m.M00 * v.X + m.M01 * v.Y + m.M02 * v.Z,
        m.M10 * v.X + m.M11 * v.Y + m.M12 * v.Z,
        m.M20 * v.X + m.M21 * v.Y + m.M22 * v.Z);

    public static Mat3 operator *(Mat3 a, Mat3 b) => new(
        a.M00 * b.M00 + a.M01 * b.M10 + a.M02 * b.M20, a.M00 * b.M01 + a.M01 * b.M11 + a.M02 * b.M21, a.M00 * b.M02 + a.M01 * b.M12 + a.M02 * b.M22,
        a.M10 * b.M00 + a.M11 * b.M10 + a.M12 * b.M20, a.M10 * b.M01 + a.M11 * b.M11 + a.M12 * b.M21, a.M10 * b.M02 + a.M11 * b.M12 + a.M12 * b.M22,
        a.M20 * b.M00 + a.M21 * b.M10 + a.M22 * b.M20, a.M20 * b.M01 + a.M21 * b.M11 + a.M22 * b.M21, a.M20 * b.M02 + a.M21 * b.M12 + a.M22 * b.M22);

    public Mat3 Transposed() => new(M00, M10, M20, M01, M11, M21, M02, M12, M22);

    public static Mat3 operator +(Mat3 a, Mat3 b) => new(
        a.M00 + b.M00, a.M01 + b.M01, a.M02 + b.M02,
        a.M10 + b.M10, a.M11 + b.M11, a.M12 + b.M12,
        a.M20 + b.M20, a.M21 + b.M21, a.M22 + b.M22);

    public static Mat3 operator -(Mat3 a, Mat3 b) => new(
        a.M00 - b.M00, a.M01 - b.M01, a.M02 - b.M02,
        a.M10 - b.M10, a.M11 - b.M11, a.M12 - b.M12,
        a.M20 - b.M20, a.M21 - b.M21, a.M22 - b.M22);

    public double Determinant() =>
        M00 * (M11 * M22 - M12 * M21) - M01 * (M10 * M22 - M12 * M20) + M02 * (M10 * M21 - M11 * M20);

    public Mat3 Inverse()
    {
        double d = Determinant();
        if (d == 0) throw new InvalidOperationException("Singular matrix.");
        double s = 1.0 / d;
        return new Mat3(
            (M11 * M22 - M12 * M21) * s, (M02 * M21 - M01 * M22) * s, (M01 * M12 - M02 * M11) * s,
            (M12 * M20 - M10 * M22) * s, (M00 * M22 - M02 * M20) * s, (M02 * M10 - M00 * M12) * s,
            (M10 * M21 - M11 * M20) * s, (M01 * M20 - M00 * M21) * s, (M00 * M11 - M01 * M10) * s);
    }

    public Vec3 Column(int j) => j switch
    {
        0 => new Vec3(M00, M10, M20),
        1 => new Vec3(M01, M11, M21),
        2 => new Vec3(M02, M12, M22),
        _ => throw new IndexOutOfRangeException(),
    };
}

/// <summary>
/// Unit quaternion, Hamilton convention, scalar first (w, x, y, z); q_EB rotates body vectors into earth:
/// v_E = q v_B q* (PHYSICS_MODEL §2.2).
/// </summary>
public readonly record struct Quat(double W, double X, double Y, double Z)
{
    public static readonly Quat Identity = new(1, 0, 0, 0);

    public static Quat operator *(Quat a, Quat b) => new(
        a.W * b.W - a.X * b.X - a.Y * b.Y - a.Z * b.Z,
        a.W * b.X + a.X * b.W + a.Y * b.Z - a.Z * b.Y,
        a.W * b.Y - a.X * b.Z + a.Y * b.W + a.Z * b.X,
        a.W * b.Z + a.X * b.Y - a.Y * b.X + a.Z * b.W);

    public double Norm => Math.Sqrt(W * W + X * X + Y * Y + Z * Z);

    public Quat Normalized()
    {
        double n = Norm;
        return new Quat(W / n, X / n, Y / n, Z / n);
    }

    public static Quat FromAxisAngle(Vec3 axis, double angleRad)
    {
        var a = axis.Normalized();
        double h = 0.5 * angleRad, s = Math.Sin(h);
        return new Quat(Math.Cos(h), a.X * s, a.Y * s, a.Z * s);
    }

    /// <summary>Earth-from-body from ISO z-y'-x'' Euler angles (yaw psi, pitch theta, roll phi).</summary>
    public static Quat FromEuler(double yawRad, double pitchRad, double rollRad) =>
        FromAxisAngle(Vec3.UnitZ, yawRad) * FromAxisAngle(Vec3.UnitY, pitchRad) * FromAxisAngle(Vec3.UnitX, rollRad);

    /// <summary>exp of the pure quaternion (0, v): exact rotation by |2v| about v (PHYSICS_MODEL §2.2).</summary>
    public static Quat ExpPure(Vec3 v)
    {
        double a = v.Length;
        if (a < 1e-300) return Identity;
        double s = Math.Sin(a) / a;
        return new Quat(Math.Cos(a), v.X * s, v.Y * s, v.Z * s);
    }

    /// <summary>Rotation matrix R_EB (body to earth).</summary>
    public Mat3 ToMatrix()
    {
        double ww = W * W, xx = X * X, yy = Y * Y, zz = Z * Z;
        double wx = W * X, wy = W * Y, wz = W * Z, xy = X * Y, xz = X * Z, yz = Y * Z;
        return new Mat3(
            ww + xx - yy - zz, 2 * (xy - wz), 2 * (xz + wy),
            2 * (xy + wz), ww - xx + yy - zz, 2 * (yz - wx),
            2 * (xz - wy), 2 * (yz + wx), ww - xx - yy + zz);
    }

    /// <summary>ISO z-y'-x'' Euler angles (psi yaw, theta pitch, phi roll) for display only (§2.2).</summary>
    public (double Yaw, double Pitch, double Roll) ToEuler()
    {
        var r = ToMatrix();
        double pitch = Math.Asin(Math.Clamp(-r.M20, -1.0, 1.0));
        double yaw = Math.Atan2(r.M10, r.M00);
        double roll = Math.Atan2(r.M21, r.M22);
        return (yaw, pitch, roll);
    }
}
