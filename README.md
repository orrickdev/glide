# Glide

Glide is a mod for Baldur's Gate II: Enhanced Edition. It makes walking creatures, and their selection circles, glide smoothly at high frame rates between the game's movement steps. Without it, a creature jumps from step to step.

Only the pictures move. The real positions of creatures and spells are never changed, so clicking, targeting and the game's rules work as before.

Glide is made of five files. `M_Glide.lua` is the main file; the other four are optional, and each needs `M_Glide.lua`.

| File | What it makes glide |
| --- | --- |
| `M_Glide.lua` | The bodies of walking creatures and their selection circles. It also holds the settings tab "Glide" and its On/Off switch. |
| `M_GlideV.lua` (Glide View) | The view, when it follows a character: while you hold a party member's number key, after a double-click on the portrait of a character who is off-screen, and while the view is locked on a creature. Without it, the view jumps in steps of several pixels as the character walks. |
| `M_GAura.lua` | Spell pictures that sit on a creature, its mirror images, and covers such as Sanctuary and the globes. They move with the creature's gliding body. |
| `M_GBeam.lua` | Beams such as Agannazar's Scorcher. Their ends stay on the gliding bodies of the caster and the target. |
| `M_GFly.lua` | Flying spell pictures and missiles, such as Magic Missile, turned the way they move; the strike of Call Lightning; the moving parts of a Fireball; sparkles. |

## Requirements

- Baldur's Gate II: Enhanced Edition, version 2.7.3.0, on Windows.
- [EEex](https://github.com/Bubb13/EEex) v1.3.1, a mod framework for the Enhanced Edition games.
- The game must be started through InfinityLoader (the program that loads EEex).

Without EEex, Glide does nothing.

## Install and remove

Install:

1. Copy `M_Glide.lua` into the `override` folder of the game.
2. Copy any of the optional files you want into the same folder: `M_GlideV.lua`, `M_GAura.lua`, `M_GBeam.lua`, `M_GFly.lua`.
3. Start the game through `InfinityLoader.exe` in the game folder.
4. In the EEex Options, turn on "Enable FPS Uncap". Without it the screen redraws only as often as the game moves creatures, and there is nothing to glide between.

Keep the file names as they are. The game loads every file in `override` whose name starts with `M_` and ends with `.lua`, so a renamed copy next to the original would be loaded as well.

Remove: delete `M_Glide.lua`, `M_GlideV.lua`, `M_GAura.lua`, `M_GBeam.lua` and `M_GFly.lua` from the `override` folder. To keep Glide without one of the optional files, delete only that file.

## Upgrade from release 2

Close the game. Copy the new `M_Glide.lua` and `M_GlideV.lua` into the `override` folder, replacing the old files of the same names, and add any of the three new files you want. Your settings in the tab "Glide" are kept.

## Settings

In the game, open the EEex Options and choose the tab "Glide". There is no key for switching the mod on or off.

| Setting | What it does | Default |
| --- | --- | --- |
| On/Off | Switches the whole mod on or off, all five files included. | on |
| Selection circles glide | A walking creature's selection circle glides with its body. When off, the circle steps with the game while the body still glides. | on |
| Circle: Glide-in on pause | When the game is paused and a circle is still on its way, it glides to the creature's real position over the glide-in time. When off, it arrives at the speed of the walk. | on |
| Body: Glide-in on pause | The same for the creature's body. | off |
| Glide-in time on pause (ms) | The glide-in time in milliseconds, from 0 to 5000. 0 has the same effect as switching both "Glide-in on pause" settings off. | 60 |
| View Damping | Glide View only: the view glides when it follows a character. When off, the view moves the game's own way. | on |
| Follow Damping (ms) | Glide View only: how long the view takes to catch up with the character it follows, from 0 to 5000. 0 means instant. | 120 |
| Jump Damping (ms) | Glide View only: how long the view takes to reach an off-screen character, from 0 to 5000. 0 means instant. | 300 |

The three spell-picture files have no settings of their own. To turn one kind of spell picture off, remove its file.

EEex saves these settings in the game's settings file, in the section "Glide". A change lasts across game starts, and it wins over the defaults written at the top of `M_Glide.lua`.

## If a file is not installed or switches itself off

Each file checks the game's program code before it changes anything. If the code is not what the file expects (another game version, or another mod changed it), the file installs nothing, and the game runs on without it:

- `M_Glide.lua` shows one error box that starts with "[Glide] not installed:" and the reason.
- `M_GAura.lua`, `M_GBeam.lua` and `M_GFly.lua` report an error that starts with "[GlideP] not installed:", "[GlideB] not installed:" or "[GlideF] not installed:".
- `M_GlideV.lua` writes a line starting with "[GlideView] not installed:" to the loader's log, only if `LogFile` is set in `InfinityLoader.ini`; it shows no error box.

Once after the game starts, `M_Glide.lua`, `M_GAura.lua`, `M_GBeam.lua` and `M_GFly.lua` check that they read a creature's id and position (and, for `M_GBeam.lua` and `M_GFly.lua`, its area) from the right places in the game's memory, by comparing them with what EEex reports for the same creature. If they differ, the file switches itself off and prints one line starting with "[Glide] switched off:", "[GlideP] switched off:", "[GlideB] switched off:" or "[GlideF] switched off:". The game keeps running. When `M_Glide.lua` switches itself off, the other files stop gliding as well, as if its On/Off switch were off.

## How it works

Each file places hooks in the game's program while the game runs. `M_Glide.lua` hooks the function that draws a creature's body and the function that draws a selection circle; both ask the same Lua code where the creature's picture belongs, so the circle and the body are drawn at the same place. `M_GAura.lua`, `M_GBeam.lua` and `M_GFly.lua` hook the functions that draw their kinds of spell pictures.

Glide View places one hook in the function that draws the area, after the game's logic has run and before anything is drawn. There it moves the view with a critically damped spring towards where the game puts it: smooth speed-up and slow-down, no overshoot. It changes only the view's position, never a creature's. It does nothing during cutscenes and while the game shakes the screen.

Every hook changes the game's program code while the game runs. Switching a setting off stops what the hook does, but the hook stays in place until the game is closed. To run the game without the hooks of one file, delete that file.

## Offline tests

The `tests` folder has three tests that run without the game. They test `M_Glide.lua`; the other four files have no offline test. They passed with Lua 5.5; other versions were not tried. Run them from this folder:

```
lua tests/glide-toggle-test.lua M_Glide.lua
lua tests/glide-circle-test.lua M_Glide.lua
lua tests/glide-refusal-test.lua M_Glide.lua
```

- `glide-toggle-test.lua` checks the settings, that no key is registered, and the check at game start.
- `glide-circle-test.lua` checks that a selection circle is drawn where the body is drawn.
- `glide-refusal-test.lua` checks that Glide installs its hooks only when it should.

Each test ends with a line such as "0 failure(s)" when everything passes.

## License

All rights reserved. You may download Glide and play with it; re-uploading it or publishing modified versions needs the author's written permission. See the file `LICENSE`.
