#include "mx5/telemetry.hpp"

#include <stdexcept>

namespace mx5 {

TelemetryWriter::TelemetryWriter(const std::string& path) {
    f_ = std::fopen(path.c_str(), "wb");
    if (!f_) throw std::runtime_error("cannot write telemetry file '" + path + "'");
}

TelemetryWriter::~TelemetryWriter() {
    if (f_) std::fclose(f_);
}

void TelemetryWriter::comment(const std::string& line) { std::fprintf(f_, "# %s\n", line.c_str()); }

void TelemetryWriter::write_column_header() {
    std::fputs("step,time_s,x_m,y_m,z_m,qw,qx,qy,qz,vx_m_s,vy_m_s,vz_m_s,p_rad_s,q_rad_s,r_rad_s,"
               "yaw_rad,pitch_rad,roll_rad,ax_m_s2,ay_m_s2,az_m_s2,Mx_N_m,My_N_m,Mz_N_m",
               f_);
    const char* names[4] = {"FL", "FR", "RL", "RR"};
    for (const char* n : names)
        std::fprintf(f_, ",delta_%s_m,delta_dot_%s_m_s,FN_%s_N,contact_%s", n, n, n, n);
    std::fputs(",Fext_x_N,Fext_y_N,Fext_z_N,Mext_x_N_m,Mext_y_N_m,Mext_z_N_m,test_loads_active,anchor_active,"
               "energy_J,power_ext_W,power_nc_W\n",
               f_);
}

void TelemetryWriter::write_row(const Vehicle& v, const SubstepDiagnostics& d, const VehicleState& s,
                                const TestLoads& loads) {
    const Euler e = to_euler_zyx(to_matrix(s.q_EB));
    const double m = v.params().mass_kg;
    const double t = static_cast<double>(s.step_count) * v.dt();
    std::fprintf(f_, "%lld,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,"
                 "%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g",
                 static_cast<long long>(s.step_count), t, s.p_E.x, s.p_E.y, s.p_E.z, s.q_EB.w, s.q_EB.x, s.q_EB.y,
                 s.q_EB.z, s.v_E.x, s.v_E.y, s.v_E.z, s.w_B.x, s.w_B.y, s.w_B.z, e.yaw, e.pitch, e.roll,
                 d.force_E_N.x / m, d.force_E_N.y / m, d.force_E_N.z / m, d.moment_B_N_m.x, d.moment_B_N_m.y,
                 d.moment_B_N_m.z);
    for (const auto& c : d.corner)
        std::fprintf(f_, ",%.17g,%.17g,%.17g,%d", c.delta_m, c.delta_dot_m_s, c.normal_force_N, c.contact ? 1 : 0);
    std::fprintf(f_, ",%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%d,%d,%.17g,%.17g,%.17g\n", loads.force_E_N.x,
                 loads.force_E_N.y, loads.force_E_N.z, loads.moment_B_N_m.x, loads.moment_B_N_m.y,
                 loads.moment_B_N_m.z, d.test_loads_active ? 1 : 0, d.anchor_active ? 1 : 0,
                 v.mechanical_energy(s), d.power_external_W, d.power_nonconservative_W);
}

}  // namespace mx5
