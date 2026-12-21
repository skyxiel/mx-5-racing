#include "mx5/brakes.hpp"

#include <algorithm>

namespace mx5 {

std::array<double, 4> brake_capacity(const BrakeParams& p, double b) {
    b = std::clamp(b, 0.0, 1.0);
    const double pr = p.max_line_pressure_Pa * b;
    const double tf = p.gain_front_N_m_per_Pa * pr, tr = p.gain_rear_N_m_per_Pa * pr;
    return {tf, tf, tr, tr};
}

double brake_bias_front(const BrakeParams& p) {
    return p.gain_front_N_m_per_Pa / (p.gain_front_N_m_per_Pa + p.gain_rear_N_m_per_Pa);
}

}  // namespace mx5
