# Galaxy Tab S11 Ultra Mali verification · 2026-12-01

**Closure · 2026-12-04.** The user accepted the physical S11 Ultra results.

## Player intent

First Steps Valley displays its authored terrain and creek on the tablet. Rooftop Gym stays responsive when Chibi starts moving, jumps, and lands.

## Verification plan

1. Confirm the connected tablet, Vulkan adapter, landscape surface, refresh, and thermal state. Use the signed Android builds from [the approved Fold5 fixes](2026-12-01-fold5-fixes-02-rooftop.md) so the tablet and handset exercise the same gameplay revision.
2. Launch both levels through Title and Atlas. Capture Valley terrain, banks, and crossing water. Check the logs for Terrain3D or Vulkan failures.
3. Capture per-app presentation intervals at stationary spawn and on the repeatable Rooftop movement and jump route. Record tail pacing and gaps of at least 50 ms. Repeat the route to see whether any gaps recur.
4. Restore the signed gameplay build, remove the temporary probe config, confirm the normal launch and present the results for user review.

## Review state

The user authorized tablet testing and requested Luna Max subagents. Both levels launched and accepted movement. Valley terrain and water rendered. Rooftop movement hitches reproduced in two traces. The result is ready for user review.

## Device results · 2026-12-01

The Galaxy Tab S11 Ultra (SM-X936B) ran Android 16 and Godot 4.7.2 Vulkan 1.3.278 Forward Mobile on ARM Mali-G925-Immortalis MC12. Android reported a 2960 × 1848 landscape SurfaceView and a 120 Hz display mode. Thermal status was 0 before and after the sampled runs. The signed route APK extends the same gameplay as checkpoint 2 with an automated Title and Atlas launch and game-driven input. Route APK SHA-256 `4D72F5BDA45CE2A4C6816D6D3C1CE55E5089DF8BD2BA2247656DCF39060EA36A`. [Display mode](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/rooftop-2-display.txt>) · [Valley route log](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/valley-1-logcat.txt>)

### First Steps Valley

The route moved 86.61 m, recorded six takeoffs and had Chibi grounded at the end. Production screenshots from touch movement show the shaped terrain, authored trail, creek banks, water, crossing log and rocks. The app logs contained no Terrain3D patch, shader-link, or Vulkan graphics pipeline failure messages. The captured adapter is outside the Adreno 740 fallback gate. The creek image verifies the visible water and ground, while individual terrain shader effects were not isolated. [Valley spawn](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/production-valley-spawn.png>) · [Creek and crossing](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/production-valley-creek.png>) · [Production Valley log](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/production-valley-logcat.txt>)

### Rooftop Gym

The course and clear sky rendered. Each game-driven 12-second route moved Chibi 30.55 m, recorded six takeoffs and ended grounded. The two usable traces sampled the advancing Chibi SurfaceView presentation track. The stationary window starts five seconds after the route probe enters the level. The second timed Rooftop capture ran its route without ADB polling or screenshots. [Rooftop game capture](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/production-rooftop-touch.png>) · [First route trace](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/rooftop-2.perfetto-trace>) · [Repeat route trace](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/rooftop-3.perfetto-trace>) · [Presentation query](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/presentation-intervals.sql>)

| Chibi SurfaceView | Presented FPS | P95 interval | P99 interval | Gaps ≥50 ms | Worst interval |
| --- | ---: | ---: | ---: | ---: | ---: |
| Rooftop 1, stationary | 106.14 | 16.68 ms | 16.73 ms | 0 | 25.02 ms |
| Rooftop 1, moving and jumping | 95.62 | 16.70 ms | 41.68 ms | 10 | 149.99 ms |
| Rooftop 2, stationary | 80.64 | 16.72 ms | 16.79 ms | 0 | 17.01 ms |
| Rooftop 2, moving and jumping | 75.55 | 16.76 ms | 49.99 ms | 7 | 133.35 ms |
| Valley, stationary | 37.29 | 33.34 ms | 33.36 ms | 0 | 33.49 ms |

The longest Rooftop interval began 0.432 and 0.446 seconds into movement, close to the first scheduled jump at 0.4 seconds. Other long gaps recurred around 6.08, 7.05, 8.2, 8.84 and 8.95 seconds. The trace establishes repeatable movement-related stalls on Mali. Animation, expression, movement effects and rendering work lack individual timing markers in this route. The cause of the stalls remains open. The Valley trace did not record the movement-end marker, so the table reports its complete stationary window only. These are short runs at the tablet's own resolution and refresh rate. [Rooftop samples](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/rooftop-2-presentation.csv>) · [Rooftop repeat](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/rooftop-3-presentation.csv>) · [Valley presentation sample](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/valley-1-presentation.csv>)

### Production build

Installed the signed uninstrumented build from checkpoint 2 with app data preserved, removed the probe configuration and verified both Atlas launches by Android touch injection. Moved to the creek in Valley, then moved and sent a jump in Rooftop. The tablet was left in Rooftop Gym. Production APK SHA-256 `730E70512A70873F64F920D2E8160EA60231A8C70B2FC8CBBD4B58BB1D879B28`. [Install result](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/production-install.txt>) · [Production Rooftop log](<C:/Users/count/Documents/chibi-tab-s11-ultra-evidence-20261201/production-rooftop-logcat.txt>)

## 2026-12-04 · User-accepted closure

The accepted record covers the two levels, the recorded movement hitches, and restoration of the signed build on the S11 Ultra. The short samples retain their original measurement conditions. Later work isolated separate causes for [the first jump](2026-12-01-tab-s11-ultra-rooftop-hitch-isolation.md) and [sustained running](2026-12-01-tab-s11-ultra-rooftop-running-hitches.md).
