# Low graphics on an entry-level phone · 26 December 2026

Finds what makes the Rooftop Gym and the bedroom slow on a phone, and measures each change to Low graphics. The changes were switched on and off inside one running build, so every row of a table shares the same view and temperature conditions.

## Setup

HUAWEI nova 14i, Adreno 610, Android 12, 2376 × 1080. Godot 4.8 stable, Mobile renderer, debug APK, vertical sync off. The character stood at each level's starting view. Each row is the median of about two seconds. GPU time is Godot's measured render time for the main viewport. "Small clouds" is the sky from #396.

## Rooftop Gym

| Case | GPU | Frame |
| --- | ---: | ---: |
| Full-size clouds, 70% | 245 ms | 246 ms |
| Small clouds, 70% | 93 ms | 96 ms |
| + simpler lighting and gentler sky light, 70% | 52 ms | 55 ms |
| the same at 60% (Low) | 42 ms | 50 ms |
| the same at 50% | 36 ms | 46 ms |

## Bedroom

| Case | GPU | Frame |
| --- | ---: | ---: |
| Small clouds, 70% | 138 ms | 140 ms |
| + simpler lighting and gentler sky light, 70% | 43 ms | 50 ms |
| the same at 60% (Low) | 37 ms | 47 ms |
| the same at 50% | 33 ms | 46 ms |

## What it shows

Light worked out at every pixel was the largest cost. In the bedroom, turning off the sun light alone saved about 80 ms. With the lighter settings, pausing scripts, physics, animation or menus did not shorten the frame, so graphics is still the limit. Frames also wait for the display's refresh, so a frame can take longer than its GPU time.

## Limits

One phone, one view in each level and no long heat test. The changes were applied by a profiling script, not by the finished feature, and the bedroom's floor and walls had not yet been split into smaller faces for lamp light. The finished build still needs a run on the phone.
