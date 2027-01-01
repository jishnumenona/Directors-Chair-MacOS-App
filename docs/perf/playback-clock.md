# Playback: the film's clock and the playhead (N-055, DC-0192) — 2026-12-30

The owner's report: a background score went silent while the film played, and
came back when the timeline was clicked. Sound effects were heard.

## What was wrong

1. **The film's clock counted frames.** `PlaybackViewModel` added 1/60 s to the
   film's time each time its timer fired. A repeating timer does not make up the
   firings the main thread was too busy for, so the film ran slower than real
   time by exactly the frames it missed. Sound files play in real time whatever
   the screen does. A 63 s score therefore ran out long before the film reached
   the end of its place; the engine still counted it as sounding (`.hold`), and
   nothing started it again until a seek placed every sound afresh.
2. **Every frame redrew the whole window.** `TimelineViewModel.playheadTime` was
   `@Published`, and the playhead moves at every frame, so every view observing
   the timeline's model was worked out again at every frame: `CentralViewStack`
   (the view on screen and the one kept alive behind it), the outline, Playback.
   `ProjectCard` reads its poster with `NSImage(contentsOf:)` in `body`, so each
   of those passes made new lazily decoded images, and Core Animation decoded
   each full PNG again at commit.
3. **Each playhead move redrew both timeline canvases.** The playhead was drawn
   inside `TimelineHeaderCanvas` and `TimelineCanvas`, so every block, shot
   picture and wave form was drawn again for a line that had moved a few points.

## How it was measured

A new scenario of the in-app runner plays the film, muted, with Playback on
screen for 20 s, then behind the Shot List and behind the Script for 12 s each,
and `--perf-project` runs it on a project of your choosing instead of the stress
project:

```bash
open "$APP" --args --perf-scenario playback --perf-project "<a COPY of a project folder>"
sample <pid> 10 -file sample.txt     # during the first 20 s, for the main thread's share
```

Counters in the report (`~/Directors Chair/perf-results/playback-*.json`):

| Counter | Meaning |
|---|---|
| `playback.frame` | one per firing of the clock's timer; total = real time while playing |
| `clock.<view>.real` / `.counted` | real time with that view on screen, and what a clock counting 1/60 s per firing would show (the clock before this fix) |
| `playback.sound.apart` | for each long sound (5 s or more, not looping) at each sync: how far its player's position is from where the film says it should be |
| `playback.sound.apartOver150ms` | how many of those were more than 0.15 s apart |
| `playback.sound.restarted` | sounds whose player had stopped and was started again |
| `body.CentralViewStack` | how many times the centre of the window was worked out again |

The project: a copy of a 269 s film with 6 music tracks (25 to 64 s each), about
55 effects and ambiences and 42 voice lines. Debug build, M3 Max 36 GB, macOS 15.0.
**The Mac was busy with other apps throughout (load average 9 to 12), so the
absolute numbers are on the low side; the steps between runs are what count.**
Raw reports: `docs/perf/playback-clock-2026-12-30/`.

## Results

Frames a second while the film played (and, in brackets, the film time a
frame-counting clock would have shown against the real time):

| Run | What had changed | Playback | Behind Shot List | Behind Script | `body.CentralViewStack` |
|---|---|---|---|---|---|
| 09-15-05Z | nothing (new counters only) | **6.9** (2.37 s of 20.45 s) | 8.4 | 11.9 | 446 |
| 09-18-10Z | nothing (repeat, sampled) | **4.6** (1.53 s of 20.03 s) | 9.9 | 9.8 | 382 |
| 09-26-53Z | timeline pictures kept decoded (`CanvasImageCache`) | 4.2 (1.42 s of 20.38 s) | 7.4 | 9.6 | 338 |
| 09-35-41Z | + the playhead on its own clock (`PlayheadClock`) | **20.4** | 16.4 | 18.3 | 38 |
| 09-49-10Z | + the playhead drawn over the canvases | **52.7** | 35.2 | 42.0 | 43 |
| 09-52-09Z | + clock exact across seeks and Play-while-playing | **51.2** (17.25 s of 20.22 s) | 31.1 | 40.8 | 40 |

So before the fix the film covered 1.4 to 2.4 s in 20 s of real time: the film
ran at about a tenth of its speed while its sound ran at full speed.

Main thread during the Playback phase (`sample`, 10 s):

| | Before (09-18-10Z) | Own clock (09-35-41Z) | Final (09-52-09Z) |
|---|---|---|---|
| PNG decode at Core Animation commit | 44% | 0% | 0% |
| Timeline canvases (`CanvasDisplayList.updateValue`) | 24% | 71% | 0.8% |
| `GraphHost.flushTransactions` | 22% | 20% | 22% |
| Idle (waiting for the next event) | 0.2% | 0.9% | **61%** |

The timeline-pictures change (09-26-53Z) made no measurable difference by
itself: the PNG decoding was the project cards' posters, not the timeline's
pictures. It is kept because the timeline no longer holds full-size pictures it
draws at thumbnail size.

How far a long sound was from the film (`playback.sound.apart`):

| Run | Mean | Worst |
|---|---|---|
| 09-15-05Z (before) | 326 ms | 927 ms |
| 09-18-10Z (before) | 60 ms | 108 ms |
| 09-26-53Z (before the playhead's own clock) | 594 ms | 894 ms |
| 09-35-41Z | 191 ms | 711 ms |
| 09-49-10Z | 77 ms | 772 ms |
| 09-52-09Z (final) | **52 ms** | **157 ms** |

About 45 to 57 ms of every figure is the player itself: a silent `AVAudioPlayer`
started with `play()` reports a position that far behind the wall clock, steady
over 5 s (probed with a command-line program on the same output device). The
"before" runs vary because the offset came from real time dropped at a seek or
at Play pressed while playing, which was one frame's gap each time: small at 60
frames a second, a quarter of a second at 4. No sound had to be started again
in any run of the final state (`playback.sound.restarted` absent): with the
clock on real time, a score no longer runs out ahead of the film.

## What changed

- `PlaybackViewModel`: the film moves by the real time since the last frame
  (`timerFired`, `performTick(elapsed:)`); the sound is matched to the film first
  in each frame, before the screen work; the 4th/5th/15th-frame throttles are
  counted in real time; a seek, and Play pressed while playing, no longer drop
  the time since the last frame.
- `PlaybackAudioEngine`: a sound whose player has stopped with the film still
  inside its place is started again where the film is (once a second at most,
  and not for the last quarter second of a file); sounds are handed over 0.4 s
  ahead of their moment instead of 0.15 s; a sound that has begun by the sound
  device's clock is not stopped when the film's clock is a few milliseconds
  short of its moment.
- `PlayheadClock` (new): the playhead's place, published on its own.
  `TimelineViewModel.playheadTime` reads and writes it and no longer announces a
  change of the model. `PlayheadOverRuler` and `PlayheadOverTracks` draw the
  playhead over the canvases; the canvases are passed no playhead and are not
  drawn again as it moves. `PlayheadFollower` listens to both.
- `CentralViewStack` no longer observes the timeline's model; Story Design, the
  one view there that shows the timeline's markers, reads them itself.
- `CanvasImageCache`: timeline pictures are kept small and already decoded.

## Not done, and worth doing

- Behind the Shot List and the Script the film still manages 31 to 42 frames a
  second, not 60. The clock is right either way; the screen is less smooth there.
- `ProjectCard`, `SceneCardView` and a few others still read pictures with
  `NSImage(contentsOf:)` in `body`. They are no longer worked out again at every
  frame of a film, but each pass that does reach them decodes a full PNG.
- The figures above are one run of each state on a busy Mac.
