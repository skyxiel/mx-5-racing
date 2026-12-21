#include "mx5/fp_env.hpp"

#include <cfenv>

#if defined(_M_X64) || defined(__x86_64__) || defined(_M_IX86) || defined(__i386__)
#include <xmmintrin.h>
#define MX5_HAVE_SSE 1
#endif

#ifndef MX5_COMPILER_ID
#define MX5_COMPILER_ID "unknown"
#endif

namespace mx5 {

bool fp_environment_ok(std::string* why) {
    if (std::fegetround() != FE_TONEAREST) {
        if (why) *why = "rounding mode is not round-to-nearest";
        return false;
    }
#ifdef MX5_HAVE_SSE
    const unsigned int csr = _mm_getcsr();
    constexpr unsigned int kFTZ = 1u << 15;  // flush-to-zero
    constexpr unsigned int kDAZ = 1u << 6;   // denormals-are-zero
    if (csr & (kFTZ | kDAZ)) {
        if (why) *why = "MXCSR has flush-to-zero or denormals-are-zero set";
        return false;
    }
#endif
    return true;
}

std::string build_description() {
    std::string s = std::string("compiler=") + MX5_COMPILER_ID;
#if defined(_MSC_FULL_VER)
    s += " msc_full_ver=" + std::to_string(_MSC_FULL_VER);
#endif
#if defined(_MSVC_LANG)
    s += " msvc_lang=" + std::to_string(_MSVC_LANG);
#endif
    s += " __cplusplus=" + std::to_string(__cplusplus);
#if defined(_MSC_VER)
    s += " flags=/fp:precise (no /fp:contract) /Zc:__cplusplus";
#else
    s += " flags=-ffp-contract=off -fno-fast-math";
#endif
#ifdef NDEBUG
    s += " config=release";
#else
    s += " config=debug";
#endif
    return s;
}

}  // namespace mx5
