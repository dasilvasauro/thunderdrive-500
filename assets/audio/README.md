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
| `time_extend.ogg` | 0.90s | Mono | No | 12.9 KB | Checkpoint time extended chime |
| `lap.ogg` | 0.55s | Mono | No | 8.1 KB | Lap completed chime |
| `eliminated.ogg` | 1.10s | Mono | No | 12.5 KB | Eliminated buzzer |
| `overtake.ogg` | 0.40s | Mono | No | 7.1 KB | Overtake Doppler whoosh + glint |
| `slipstream.ogg` | 1.00s | Mono | Yes | 11.4 KB | Slipstream aerodynamic draft hum |

## Announcer Voice Lines

| File | Duration | Channels | Loop | Size | Description |
| --- | ---: | :---: | :---: | ---: | --- |
| `vo_title.ogg` | 2.50s | Mono | No | 25.7 KB | Announcer: "THUNDER DRIVE five hundred!" |
| `vo_select_mode.ogg` | 1.84s | Mono | No | 21.1 KB | Announcer: "Select game mode" |
| `vo_select_course.ogg` | 1.58s | Mono | No | 18.4 KB | Announcer: "Select course" |
| `vo_select_car.ogg` | 1.73s | Mono | No | 20.8 KB | Announcer: "Select your car" |
| `vo_select_trans.ogg` | 1.99s | Mono | No | 21.7 KB | Announcer: "Select transmission" |
| `vo_automatic.ogg` | 1.23s | Mono | No | 15.2 KB | Announcer: "Automatic" |
| `vo_manual.ogg` | 1.14s | Mono | No | 14.5 KB | Announcer: "Manual" |
| `vo_get_ready.ogg` | 1.16s | Mono | No | 14.3 KB | Announcer: "Get ready!" |
| `vo_go.ogg` | 2.57s | Mono | No | 23.5 KB | Announcer: "Green flag! Go go go!" |
| `vo_final_lap.ogg` | 1.34s | Mono | No | 15.6 KB | Announcer: "Final lap!" |
| `vo_time_extended.ogg` | 1.60s | Mono | No | 17.2 KB | Announcer: "Time extended!" |
| `vo_game_over.ogg` | 1.23s | Mono | No | 15.6 KB | Announcer: "Game over" |
| `vo_time_over.ogg` | 1.28s | Mono | No | 14.9 KB | Announcer: "Time over" |
| `vo_pit_in.ogg` | 1.09s | Mono | No | 12.1 KB | Announcer: "Pit in!" |
| `vo_pit_out.ogg` | 1.31s | Mono | No | 13.3 KB | Announcer: "Go go go!" |
| `vo_eliminated.ogg` | 1.27s | Mono | No | 14.9 KB | Announcer: "Eliminated!" |
| `vo_winner.ogg` | 0.92s | Mono | No | 11.7 KB | Announcer: "Winner!" |
| `vo_new_record.ogg` | 1.24s | Mono | No | 14.5 KB | Announcer: "New record!" |
| `vo_continue.ogg` | 1.21s | Mono | No | 14.3 KB | Announcer: "Continue?" |
| `vo_checkered.ogg` | 1.56s | Mono | No | 15.5 KB | Announcer: "Checkered flag!" |
| `vo_hurry.ogg` | 1.16s | Mono | No | 13.9 KB | Announcer: "Hurry up!" |
| `vo_rolling.ogg` | 1.44s | Mono | No | 16.0 KB | Announcer: "Rolling start!" |
| `vo_position_up.ogg` | 1.26s | Mono | No | 15.7 KB | Announcer: "Nice pass!" |
| `vo_slipstream.ogg` | 1.34s | Mono | No | 14.6 KB | Announcer: "Slipstream!" |
| `vo_rival.ogg` | 1.64s | Mono | No | 18.4 KB | Announcer: "Rival approaching!" |

**Total**: 66 files, 8.80 MB
