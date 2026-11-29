// crackdown2 - trace the Live network engine's receive path (--net_engine_trace, off by default)
//
// Guest 0x82C7B680 posts a receive on the engine's UDP socket (r3 = engine object). From the recompiled code:
// engine+4 is a counter bumped when WSARecvFrom reports WSA_IO_PENDING (997), engine+168 is a per-call
// receive limit, engine+416 is the OVERLAPPED shared by every post, engine+440 is a free list of 1264-byte
// receive contexts, and engine+444 is the context currently being filled (from address at ctx+16, fromlen
// at ctx+32, WSABUF at ctx+36, bytes received at ctx+44).
//
// Guest 0x82C7A930 is the packet dispatcher. It builds a 64 bit key from the sender (port << 32 | ip, ctx+18
// and ctx+20), looks it up in the peer table at engine+312, and
//   known sender   -> sub_82C829F8(peer, ctx)
//   unknown sender -> dropped unless bit 31 of [engine+448] is set, else sub_82C79EF0(engine).
// The post function calls the dispatcher directly only when WSARecvFrom completes immediately.
//
// These hooks only log. They call the original function unchanged.

#include "generated/default/crackdown2_init.h"

#include <atomic>

#include <rex/cvar.h>
#include <rex/hook.h>
#include <rex/logging/macros.h>

REXCVAR_DEFINE_BOOL(net_engine_trace, false, "Crackdown2",
                    "Log the Live network engine's receive posts and packet dispatch (first 60 of each)");

namespace {
constexpr int kLogLimit = 60;
std::atomic<int> g_posts{0};
std::atomic<int> g_dispatches{0};
std::atomic<int> g_new_sender{0};
std::atomic<int> g_known_peer{0};
}  // namespace

REX_HOOK_RAW(sub_82C7B680) {
  if (!REXCVAR_GET(net_engine_trace)) {
    __imp__sub_82C7B680(ctx, base);
    return;
  }
  const uint32_t engine = ctx.r3.u32;
  const int n = g_posts.fetch_add(1);
  const bool log = n < kLogLimit;
  if (log) {
    REXLOG_INFO("netengine post #{}: engine={:08X} pending={} limit={} flags448={:08X}", n, engine,
                REX_LOAD_U32(engine + 4), REX_LOAD_U32(engine + 168), REX_LOAD_U32(engine + 448));
  }
  __imp__sub_82C7B680(ctx, base);
  if (log) {
    REXLOG_INFO("netengine post #{} done: r3={} pending={}", n, ctx.r3.s32, REX_LOAD_U32(engine + 4));
  }
}

REX_HOOK_RAW(sub_82C7A930) {
  if (REXCVAR_GET(net_engine_trace)) {
    const uint32_t engine = ctx.r3.u32;
    const uint32_t rc = REX_LOAD_U32(engine + 444);
    const int n = g_dispatches.fetch_add(1);
    if (n < kLogLimit) {
      REXLOG_INFO(
          "netengine dispatch #{}: engine={:08X} ctx={:08X} from={:08X}:{} bytes={} flags448={:08X}", n,
          engine, rc, REX_LOAD_U32(rc + 20), REX_LOAD_U16(rc + 18), REX_LOAD_U32(rc + 44),
          REX_LOAD_U32(engine + 448));
    }
  }
  __imp__sub_82C7A930(ctx, base);
}

REX_HOOK_RAW(sub_82C79EF0) {
  if (REXCVAR_GET(net_engine_trace)) {
    const int n = g_new_sender.fetch_add(1);
    if (n < kLogLimit) REXLOG_INFO("netengine new-sender handler #{}: engine={:08X}", n, ctx.r3.u32);
  }
  __imp__sub_82C79EF0(ctx, base);
}

REX_HOOK_RAW(sub_82C829F8) {
  if (REXCVAR_GET(net_engine_trace)) {
    const int n = g_known_peer.fetch_add(1);
    if (n < kLogLimit) {
      REXLOG_INFO("netengine known-peer handler #{}: peer={:08X} ctx={:08X}", n, ctx.r3.u32, ctx.r4.u32);
    }
  }
  __imp__sub_82C829F8(ctx, base);
}
