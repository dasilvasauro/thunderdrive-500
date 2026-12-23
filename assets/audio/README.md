# THUNDERDRIVE 500 — Audio Assets

All audio assets are procedurally synthesized offline by `tools/audio/gen_audio.py`
(zero external samples) and encoded as OGG Vorbis at 44.1 kHz:
- **Music & Jingles**: Stereo, normalized to `-1.0 dBFS`, Vorbis `-q:a 5`
- **SFX & Announcer VO**: Mono (except stereo crowd tracks), normalized to `-3.0 dBFS`, Vorbis `-q:a 4`
- **Looping assets**: Rendered circularly (events & filters wrap seamlessly with zero clicks/fades).

## Music & Jingles

| File | Duration | Channels | Loop | Size | Description |
| --- | ---: | :---: | :---: | ---: | --- |
| `music_title.ogg` | 69.47s | Stereo | Yes | 1260.8 KB | Anthemic heroic arcade rock title theme (E major, 152 BPM) |
| `music_select.ogg` | 32.73s | Stereo | Yes | 585.9 KB | Urgent high-speed car/course select rock (A mixolydian, 176 BPM) |
| `music_race1.ogg` | 78.99s | Stereo | Yes | 1461.0 KB | Sunny speedway anthem, upbeat major/mixolydian rock (D mixolydian, 158 BPM) |
| `music_race2.ogg` | 74.81s | Stereo | Yes | 1366.9 KB | Canyon road course, heavy minor galloping hard rock (E minor, 154 BPM) |
| `music_race3.ogg` | 78.00s | Stereo | Yes | 1437.6 KB | Night neon city driving minor synth-rock with pads & arps (C minor, 160 BPM) |
| `music_race4.ogg` | 76.10s | Stereo | Yes | 1379.8 KB | Twilight superspeedway fast shuffle/boogie hard rock (A blues, 164 BPM, 12/8) |
| `music_race5.ogg` | 74.29s | Stereo | Yes | 1346.2 KB | Daytona Tri-Oval triumphant Sega-style arena rock anthem (F major, 168 BPM) |
| `music_results.ogg` | 26.67s | Stereo | Yes | 486.1 KB | Triumphant victory groove for race results (G major, 144 BPM) |
| `jingle_finish.ogg` | 4.18s | Stereo | No | 85.2 KB | Checkered-flag victory fanfare one-shot |
| `jingle_gameover.ogg` | 4.63s | Stereo | No | 91.3 KB | Classic arcade rock game over sting one-shot |
| `jingle_record.ogg` | 3.33s | Stereo | No | 69.2 KB | New record fanfare sting one-shot |

## Sound Effects (SFX)

| File | Duration | Channels | Loop | Size | Description |
| --- | ---: | :---: | :---: | ---: | --- |
| `engine_low.ogg` | 1.00s | Mono | Yes | 7.3 KB | V8 low RPM rumble (pitch-shiftable) |
| `engine_high.ogg` | 1.00s | Mono | Yes | 11.3 KB | V8 high RPM scream (pitch-shiftable) |
| `engine_ai.ogg` | 1.00s | Mono | Yes | 12.6 KB | Buzzier opponent engine |
| `tire_screech.ogg` | 1.50s | Mono | Yes | 15.6 KB | Tire screech / drift squeal |
| `curb_rumble.ogg` | 0.50s | Mono | Yes | 6.3 KB | Rumble strip / curb thumps |
| `wind.ogg` | 2.00s | Mono | Yes | 14.8 KB | High-speed aerodynamic wind rush |
| `scrape_loop.ogg` | 1.00s | Mono | Yes | 12.7 KB | Metal guardrail scrape |
| `offroad_loop.ogg` | 1.00s | Mono | Yes | 11.6 KB | Gravel / off-road rumble |
| `crowd_loop.ogg` | 4.00s | Stereo | Yes | 52.8 KB | Stadium crowd roar + cheering + air horns |
| `crowd_cheer.ogg` | 3.00s | Stereo | No | 47.1 KB | Stadium crowd cheer burst |
| `crash_heavy.ogg` | 1.40s | Mono | No | 15.3 KB | Heavy car impact & debris |
| `crash_light.ogg` | 0.45s | Mono | No | 7.1 KB | Light bumper bump |
| `shift.ogg` | 0.18s | Mono | No | 4.8 KB | Sequential gear shift clunk |
| `backfire.ogg` | 0.35s | Mono | No | 6.3 KB | Exhaust backfire pop |
| `beep_count.ogg` | 0.32s | Mono | No | 6.2 KB | Start countdown beep |
| `beep_go.ogg` | 0.65s | Mono | No | 9.8 KB | Start GO! synth blast |
| `firework_launch.ogg` | 0.85s | Mono | No | 10.7 KB | Firework whistle launch |
| `firework_boom.ogg` | 1.60s | Mono | No | 19.3 KB | Firework sky burst & crackle |
| `air_wrench.ogg` | 0.55s | Mono | No | 8.2 KB | Pit stop pneumatic air wrench |
| `jack.ogg` | 0.40s | Mono | No | 7.2 KB | Pit stop pneumatic jack |
| `pit_go.ogg` | 0.60s | Mono | No | 8.9 KB | Pit stop release chime |
| `ui_move.ogg` | 0.08s | Mono | No | 4.5 KB | UI cursor move blip |
| `ui_select.ogg` | 0.22s | Mono | No | 5.6 KB | UI confirm selection |
| `ui_back.ogg` | 0.18s | Mono | No | 5.4 KB | UI cancel / back blip |
| `ui_tick.ogg` | 0.05s | Mono | No | 3.9 KB | UI timer tick |
| `ui_start.ogg` | 0.75s | Mono | No | 10.9 KB | Press Start / coin-in fanfare |
| `coin_in.ogg` | 0.62s | Mono | No | 7.7 KB | Arcade coin insert metallic chime |
| `time_extend.ogg` | 0.90s | Mono | No | 12.9 KB | Checkpoint time extended chime |
| `lap.ogg` | 0.55s | Mono | No | 8.1 KB | Lap completed chime |
| `eliminated.ogg` | 1.10s | Mono | No | 12.5 KB | Eliminated buzzer |
| `overtake.ogg` | 0.40s | Mono | No | 7.1 KB | Overtake Doppler whoosh + glint |
| `slipstream.ogg` | 1.00s | Mono | Yes | 11.4 KB | Slipstream aerodynamic draft hum |

## Announcer Voice Lines

| File | Duration | Channels | Loop | Size | Description |
| --- | ---: | :---: | :---: | ---: | --- |
| `vo_title.ogg` | 2.84s | Mono | No | 24.0 KB | Announcer: "Arizona Five Hundred! Yeah!" |
| `vo_coin.ogg` | 3.16s | Mono | No | 28.1 KB | Announcer: "Credit accepted! Ready to race!" |
| `vo_select_mode.ogg` | 1.23s | Mono | No | 13.3 KB | Announcer: "Select your mode!" |
| `vo_select_course.ogg` | 1.33s | Mono | No | 13.8 KB | Announcer: "Select your course!" |
| `vo_select_car.ogg` | 1.20s | Mono | No | 12.3 KB | Announcer: "Choose your car!" |
| `vo_select_trans.ogg` | 1.38s | Mono | No | 14.1 KB | Announcer: "Select transmission!" |
| `vo_automatic.ogg` | 1.02s | Mono | No | 11.6 KB | Announcer: "Automatic!" |
| `vo_manual.ogg` | 1.53s | Mono | No | 15.2 KB | Announcer: "Manual transmission!" |
| `vo_get_ready.ogg` | 0.91s | Mono | No | 10.4 KB | Announcer: "Get ready!" |
| `vo_go.ogg` | 3.02s | Mono | No | 26.1 KB | Announcer: "Green flag! Go, go, go!" |
| `vo_final_lap.ogg` | 2.64s | Mono | No | 23.3 KB | Announcer: "Final lap! Give it everything!" |
| `vo_time_extended.ogg` | 2.69s | Mono | No | 25.0 KB | Announcer: "Time extended! Keep pushing!" |
| `vo_game_over.ogg` | 0.94s | Mono | No | 10.6 KB | Announcer: "Game over!" |
| `vo_time_over.ogg` | 1.05s | Mono | No | 11.0 KB | Announcer: "Time over!" |
| `vo_pit_in.ogg` | 2.99s | Mono | No | 26.5 KB | Announcer: "Box, box! Pit lane!" |
| `vo_pit_out.ogg` | 3.09s | Mono | No | 25.5 KB | Announcer: "Go, go, go! Back on track!" |
| `vo_eliminated.ogg` | 1.13s | Mono | No | 12.9 KB | Announcer: "Eliminated!" |
| `vo_winner.ogg` | 3.01s | Mono | No | 26.4 KB | Announcer: "Checkered flag! You are the champion!" |
| `vo_new_record.ogg` | 2.84s | Mono | No | 25.8 KB | Announcer: "New track record! Incredible!" |
| `vo_continue.ogg` | 0.96s | Mono | No | 10.4 KB | Announcer: "Continue?" |
| `vo_checkered.ogg` | 2.67s | Mono | No | 23.5 KB | Announcer: "Checkered flag! Great race!" |
| `vo_hurry.ogg` | 2.43s | Mono | No | 22.3 KB | Announcer: "Hurry up! Step on it!" |
| `vo_rolling.ogg` | 3.74s | Mono | No | 29.0 KB | Announcer: "Gentlemen, start your engines! Rolling start!" |
| `vo_position_up.ogg` | 1.06s | Mono | No | 11.1 KB | Announcer: "What a pass!" |
| `vo_slipstream.ogg` | 1.11s | Mono | No | 12.4 KB | Announcer: "Slipstream!" |
| `vo_rival.ogg` | 2.72s | Mono | No | 23.6 KB | Announcer: "Watch out! Rival approaching!" |

**Total**: 69 files, 10.20 MB
