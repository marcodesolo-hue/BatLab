# BatLab

A tiny placeholder 3D table tennis game for trying out a mouse-driven bat, with spin and a computer opponent.
Boxes, a sphere and flat colours only: the point is how it plays, not how it looks.

![screenshot](docs/screenshot.png)

## How to run

Double-click route: open Godot 4.7, choose **Import**, pick this folder's `project.godot`, then press **F5** (Play).

Terminal route:

```
/Applications/Godot.app/Contents/MacOS/Godot --path ~/Projects/BatLab
```

## Controls

| What | How |
| --- | --- |
| Move the bat | Move the mouse. The bat sits under the pointer all the time, no button needed. |
| Hit the ball | Swipe the bat through the ball after it has bounced once on your side. |
| Soft block | Hold the bat still in the ball's path. |
| Harder / deeper shot | Swipe faster. The same swipe counts for much more from further back. |
| Aim | Swipe a little to the side. Keep it mostly forward: a very diagonal swipe from far back goes wide. |
| Serve | The ball hangs in front of you and slides with the bat. Swipe forward through it. |
| Toss the serve | Optional: left click while the ball hangs and it goes up about a foot. Hit it on the way. |
| Opponent level | `1` Easy, `2` Medium, `3` Hard |
| Camera style | `C` swaps between the two camera styles (see Camera below) |
| Restart the match | `R` |
| Free the mouse | `Esc` (click in the window to grab it again) |

The bat's height is automatic: it rises or drops to meet a ball that is coming to you and is close.
The dark disc under the ball is its shadow (use it to read height). The yellow disc is where the shot will land.
The bottom lines of the screen repeat the controls, and a small green label names the spin of every shot.

## Spin

Each kind of spin has a "by feel" way and an easy button way. Use whichever you like; they can be mixed.

| Spin | By feel | Easy way | What the ball does |
| --- | --- | --- | --- |
| Topspin | Automatic: the harder the swipe, the more topspin | (nothing to press) | Dips down onto the table and shoots forward low after the bounce |
| Backspin | Slow the pointer down sharply just as you meet the ball (a "stop dead" swipe) | Hold the **right mouse button** while you hit | Floats, lands shorter than you aimed, and nearly stops on the bounce |
| Sidespin | Draw a small circle with the mouse just before the hit | Hold **A** or **D** | Swerves out to one side and comes back, then kicks the other way off the bounce |

Which way is which (as you see it on screen):

- **A**, or a **counter-clockwise** circle = "side L": the ball swerves to the **left** first, comes back to its landing spot, then kicks to the **right** off the bounce.
- **D**, or a **clockwise** circle = "side R": the mirror image (out to the right, back, kicks left).

Sidespin builds up: A/D reach full strength after 0.3 s, a circle needs one full turn. Either fades away over 1.5 s after you stop, and the label shows "sidespin ready" while some is stored. Strong sidespin replaces topspin.

Spin on a serve: the plain serve is the default. Hold A/D or the right button (or swipe hard for topspin) and it becomes a spin serve. Circles and the "slow down" gesture are switched off for serves so that lining up the bat does not add spin by accident.

The opponent's spin matters too:

- Its **sidespin** turns your shot off to one side (up to 20 degrees). Answer with the opposite sidespin to cancel it: the label says which one it used, so answer "side L" with **D** and "side R" with **A**. The same sidespin makes it worse.
- Its **backspin** makes a topspin drive drop short and slow. Answer backspin with backspin (right button) or a soft flat block and the shot is not disturbed.

## Rules

- First to 11, win by 2. At 15-15 the next point wins.
- Serve changes every 2 points (every point from 10-10).
- A serve must bounce on your side, then on the other side. If it clips the net and still lands in, it is a **let** and is played again.
- In a rally a ball that clips the net and lands in is good.
- Touching the ball over the table before it has bounced on your side (a volley) loses the point. So does hitting it twice.

## The opponent

It works out where your shot will go at the moment you hit it, waits a reaction time, then moves its bat there at a limited speed. It can be too slow, out of reach, or simply give up on a ball it cannot get.
It chooses between returns (back at you, deep, down the line, cross-court, drop shot, a put-away on a high ball, a soft float from far back), likes to play a few steady balls and then a hard finisher, makes more mistakes when its focus is low, can misread your sidespin, and gets tired in long rallies (less power, slower reactions). It serves plain, sidespin and backspin serves depending on its level.

The three levels are three lists of attributes (`OPP_LEVELS` in `scripts/tuning.gd`).

## Camera

The camera always looks at the same spot (`CAM_LOOK_TARGET`), so the table stays in the middle of the picture.
Press `C` to swap between two styles; the bottom line shows which one is on.

- **Follows your mouse side** (default): move the pointer near the left or right edge of the window and the camera steps 2 ft that way and 2 ft back. It comes back when the pointer returns past the middle.
- **Follows the opponent's shot**: the camera slides sideways towards where the opponent's shot is heading, and back to the middle afterwards.

The "pull back on fast shots" move is switched off (`CAM_PULL_ENABLED`).

## Where the dials are

Every number is in **`scripts/tuning.gd`**, one per line with a short comment.
Change a number, save, run again. Good ones to start with:

- `REQUIRE_HOLD`: `true` makes the bat work only while the left button is held; let go and it glides home. Default `false` (bat always follows the mouse).
- `HIT_SPEED_MULT`: how forgiving a moving bat is.
- `CONTROL`, `BAT_SPEED`, `SERVE_POWER`, `SPIN_STAT`, `TOPSPIN_STAT`, `CHOP_STAT`, `SERVE_SPIN_STAT`: your bat's stats (0 to 1).
- `SERVE_SIDE_GAIN`, `SERVE_KEEP_ON_TABLE`: how touchy the serve is sideways.
- `SERVE_AUTO_TOPSPIN`: `false` keeps hard serves plain.
- `CHOP_*`, `CIRCLE_*`, `KEY_SIDE_*`: how the spin gestures are detected.
- `SIDE_TURN_MAX_DEG`, `BACKSPIN_DROP_*`: how much the opponent's spin disturbs your shot.
- `TOPSPIN_*`, `BACKSPIN_*`, `SIDE_*` near the top: what spin does to the ball in the air and at the bounce.
- `OPP_LEVELS`: the three opponents. `pace` is the quickest way to make one faster or slower overall.
- `OPP_STEER_MODE`: `"default"` plays straight. Others make it try harder or ease off depending on the score (`"training"`, `"leans_to_win"`, `"leans_to_lose"`, `"should_win"`, `"should_lose"`).
- `VOLLEY_LOSES_POINT`, `SUDDEN_DEATH_AT`: rule switches.
- `CAM_MODE`, `CAM_FOV`, `CAM_ZONE_*`, `CAM_SLIDE_*`, `CAM_AGILITY`, `CAM_GRIP`, `CAM_PULL_ENABLED`: the camera.
- `GRAVITY`: lower is floatier.

## What is where

```
project.godot            Godot project file
scenes/main.tscn         the one scene (just a node with scripts/game.gd on it)
scripts/tuning.gd        ALL the numbers
scripts/game.gd          builds the boxes, reads the mouse and keys, moves the camera, draws the score
scripts/sim/ball.gd      ball flight with spin, table bounce, net, table edge, floor
scripts/sim/bat.gd       mouse ray onto the bat plane, automatic height, swipe memory, hold mode
scripts/sim/hit_test.gd  did the bat hit the ball (swept, so fast swipes cannot pass through)
scripts/sim/shot_math.gd swipe -> landing spot, speed, spin, launch that clears the net; serves
scripts/sim/gestures.gd  the spin gestures (circle, slowing down, A/D keys)
scripts/sim/rules.gd     score, serve rotation, deuce, sudden death
scripts/sim/rally.gd     one match: steps the ball and decides who wins each point (lets, volleys, double hits)
scripts/sim/opponent.gd  the computer player
scripts/sim/camera_math.gd  camera maths (slide, zones, where a point is on screen)
scripts/sim/camera_rig.gd   where the camera should be right now, in either style
tests/run_all.gd         headless tests
```

Everything in `scripts/sim/` is plain script with no scene needed, so it can be tested without a window.

## Tests

```
/Applications/Godot.app/Contents/MacOS/Godot --headless --path ~/Projects/BatLab -s res://tests/run_all.gd
```

Prints a PASS or FAIL line per test and a final count. The exit code is non-zero if anything failed.
(Godot also prints a harmless "ObjectDB instances were leaked at exit" note after the count.)

## Scripted run (no person at the mouse)

A pretend mouse can play your side, to check the whole chain from pointer to shot:

```
# two simulated minutes, no window
/Applications/Godot.app/Contents/MacOS/Godot --headless --path ~/Projects/BatLab --fixed-fps 60 --quit-after 7200 -- --demo

# open a window, save one picture, close again
/Applications/Godot.app/Contents/MacOS/Godot --path ~/Projects/BatLab -- --demo --screenshot=$HOME/Projects/BatLab/docs/screenshot.png
```

Add `--level=1`, `--level=2` or `--level=3` after `--demo` to pick the opponent.
The pretend player is weak on purpose (it only swipes straight ahead); it is there to exercise the code, not to win.

## Notes

- 1 unit = 1 foot. You are on the -z side, the opponent on +z, the net at z = 0.
- Because the camera looks towards +z, world +x is on the LEFT of the screen. "Side L" spin swerves towards +x.
- The ball is stepped 240 times a second; spin numbers written "per hundredth of a second" are scaled to that step.
- No sound, no art. Placeholder on purpose.
