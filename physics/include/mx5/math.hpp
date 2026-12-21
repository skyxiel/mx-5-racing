// Small fixed-size vector / matrix / quaternion types for the physics core.
// All double precision (PHYSICS_MODEL §1.1). No FMA intrinsics, fixed evaluation order.
#pragma once
#include <cmath>

namespace mx5 {

struct Vec3 {
    double x = 0.0, y = 0.0, z = 0.0;
};

inline Vec3 operator+(const Vec3& a, const Vec3& b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
inline Vec3 operator-(const Vec3& a, const Vec3& b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
inline Vec3 operator-(const Vec3& a) { return {-a.x, -a.y, -a.z}; }
inline Vec3 operator*(double s, const Vec3& a) { return {s * a.x, s * a.y, s * a.z}; }
inline Vec3 operator*(const Vec3& a, double s) { return {s * a.x, s * a.y, s * a.z}; }
inline Vec3& operator+=(Vec3& a, const Vec3& b) { a.x += b.x; a.y += b.y; a.z += b.z; return a; }
inline double dot(const Vec3& a, const Vec3& b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
inline Vec3 cross(const Vec3& a, const Vec3& b) {
    return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}
inline double norm(const Vec3& a) { return std::sqrt(dot(a, a)); }

// Row-major 3x3 matrix, acting on column vectors.
struct Mat3 {
    double m[3][3] = {{0, 0, 0}, {0, 0, 0}, {0, 0, 0}};
    static Mat3 identity() { Mat3 r; r.m[0][0] = r.m[1][1] = r.m[2][2] = 1.0; return r; }
};

inline Vec3 operator*(const Mat3& A, const Vec3& v) {
    return {A.m[0][0] * v.x + A.m[0][1] * v.y + A.m[0][2] * v.z,
            A.m[1][0] * v.x + A.m[1][1] * v.y + A.m[1][2] * v.z,
            A.m[2][0] * v.x + A.m[2][1] * v.y + A.m[2][2] * v.z};
}
inline Mat3 operator*(const Mat3& A, const Mat3& B) {
    Mat3 r;
    for (int i = 0; i < 3; ++i)
        for (int j = 0; j < 3; ++j)
            r.m[i][j] = A.m[i][0] * B.m[0][j] + A.m[i][1] * B.m[1][j] + A.m[i][2] * B.m[2][j];
    return r;
}
inline Mat3 transpose(const Mat3& A) {
    Mat3 r;
    for (int i = 0; i < 3; ++i)
        for (int j = 0; j < 3; ++j) r.m[i][j] = A.m[j][i];
    return r;
}
inline Vec3 mul_transpose(const Mat3& A, const Vec3& v) {  // A^T v
    return {A.m[0][0] * v.x + A.m[1][0] * v.y + A.m[2][0] * v.z,
            A.m[0][1] * v.x + A.m[1][1] * v.y + A.m[2][1] * v.z,
            A.m[0][2] * v.x + A.m[1][2] * v.y + A.m[2][2] * v.z};
}
inline double det(const Mat3& A) {
    return A.m[0][0] * (A.m[1][1] * A.m[2][2] - A.m[1][2] * A.m[2][1]) -
           A.m[0][1] * (A.m[1][0] * A.m[2][2] - A.m[1][2] * A.m[2][0]) +
           A.m[0][2] * (A.m[1][0] * A.m[2][1] - A.m[1][1] * A.m[2][0]);
}
// Inverse by cofactors; caller guarantees non-singular (inertia tensor is checked at load).
inline Mat3 inverse(const Mat3& A) {
    const double d = det(A);
    Mat3 r;
    r.m[0][0] = (A.m[1][1] * A.m[2][2] - A.m[1][2] * A.m[2][1]) / d;
    r.m[0][1] = (A.m[0][2] * A.m[2][1] - A.m[0][1] * A.m[2][2]) / d;
    r.m[0][2] = (A.m[0][1] * A.m[1][2] - A.m[0][2] * A.m[1][1]) / d;
    r.m[1][0] = (A.m[1][2] * A.m[2][0] - A.m[1][0] * A.m[2][2]) / d;
    r.m[1][1] = (A.m[0][0] * A.m[2][2] - A.m[0][2] * A.m[2][0]) / d;
    r.m[1][2] = (A.m[0][2] * A.m[1][0] - A.m[0][0] * A.m[1][2]) / d;
    r.m[2][0] = (A.m[1][0] * A.m[2][1] - A.m[1][1] * A.m[2][0]) / d;
    r.m[2][1] = (A.m[0][1] * A.m[2][0] - A.m[0][0] * A.m[2][1]) / d;
    r.m[2][2] = (A.m[0][0] * A.m[1][1] - A.m[0][1] * A.m[1][0]) / d;
    return r;
}

// Unit quaternion, Hamilton convention, scalar first (w, x, y, z); q_EB rotates body vectors
// into earth: v_E = q v_B q* (PHYSICS_MODEL §2.2).
struct Quat {
    double w = 1.0, x = 0.0, y = 0.0, z = 0.0;
};

inline Quat operator*(const Quat& a, const Quat& b) {  // Hamilton product a ⊗ b
    return {a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z,
            a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
            a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
            a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w};
}
inline double norm(const Quat& q) { return std::sqrt(q.w * q.w + q.x * q.x + q.y * q.y + q.z * q.z); }
inline Quat normalized(const Quat& q) {
    const double n = norm(q);
    return {q.w / n, q.x / n, q.y / n, q.z / n};
}
// exp of the pure quaternion (0, ½·ω·dt): rotation by |ω|dt about ω/|ω| (exact for constant ω).
inline Quat exp_half_rotation(const Vec3& omega, double dt) {
    const double wn = norm(omega);
    const double half_angle = 0.5 * wn * dt;
    // sin(half_angle)/|ω|, with a series below 1e-8 rad to avoid 0/0 (error < 1e-24 relative).
    double s_over_w;
    if (half_angle < 1e-8) {
        s_over_w = 0.5 * dt * (1.0 - half_angle * half_angle / 6.0);
    } else {
        s_over_w = std::sin(half_angle) / wn;
    }
    return {std::cos(half_angle), omega.x * s_over_w, omega.y * s_over_w, omega.z * s_over_w};
}
// Rotation matrix R_EB (body → earth) from a unit quaternion.
inline Mat3 to_matrix(const Quat& q) {
    Mat3 R;
    const double ww = q.w * q.w, xx = q.x * q.x, yy = q.y * q.y, zz = q.z * q.z;
    R.m[0][0] = ww + xx - yy - zz;
    R.m[0][1] = 2.0 * (q.x * q.y - q.w * q.z);
    R.m[0][2] = 2.0 * (q.x * q.z + q.w * q.y);
    R.m[1][0] = 2.0 * (q.x * q.y + q.w * q.z);
    R.m[1][1] = ww - xx + yy - zz;
    R.m[1][2] = 2.0 * (q.y * q.z - q.w * q.x);
    R.m[2][0] = 2.0 * (q.x * q.z - q.w * q.y);
    R.m[2][1] = 2.0 * (q.y * q.z + q.w * q.x);
    R.m[2][2] = ww - xx - yy + zz;
    return R;
}
// Quaternion from ISO z–y′–x″ Euler angles (yaw ψ, pitch θ, roll φ): R = Rz(ψ)·Ry(θ)·Rx(φ).
inline Quat from_euler_zyx(double yaw, double pitch, double roll) {
    const Quat qz{std::cos(0.5 * yaw), 0, 0, std::sin(0.5 * yaw)};
    const Quat qy{std::cos(0.5 * pitch), 0, std::sin(0.5 * pitch), 0};
    const Quat qx{std::cos(0.5 * roll), std::sin(0.5 * roll), 0, 0};
    return qz * qy * qx;
}
struct Euler {
    double yaw = 0, pitch = 0, roll = 0;  // ψ, θ (+ nose down), φ (+ right side down), rad
};
// Output only (PHYSICS_MODEL §2.2): never integrated.
inline Euler to_euler_zyx(const Mat3& R) {
    Euler e;
    double s = -R.m[2][0];
    if (s > 1.0) s = 1.0;
    if (s < -1.0) s = -1.0;
    e.pitch = std::asin(s);
    e.yaw = std::atan2(R.m[1][0], R.m[0][0]);
    e.roll = std::atan2(R.m[2][1], R.m[2][2]);
    return e;
}

}  // namespace mx5
