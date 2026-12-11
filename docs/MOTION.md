# Motion

Reef follows the **M3 Expressive motion scheme**: springs instead of fixed-duration easing, split into **spatial** motion (position, size, shape, corner radius) and **effects** motion (opacity, color, blur, font axes). Each has three speeds.

## Springs

These are M3 Expressive's spring tokens. Spatial springs bounce; effects springs never do (damping 1), so colors and opacity never overshoot.

| Token | Stiffness | Damping | Use in Reef |
| --- | --- | --- | --- |
| `spatial-fast` | 800 | 0.7 | Toggle thumb, pressed-button squash, cay hover grow, wrong-password shake |
| `spatial-default` | 380 | 0.85 | The Island expanding and collapsing, Tide panels sliding in, search popping up from the Navigator cay |
| `spatial-slow` | 200 | 0.85 | Island to Pearl morph (power actions, voice), workspace overview zoom, the edit islands flying to the top for the Bar and Wallpaper sections and the Island moving to another place (Move out of the way) |
| `spatial-bouncy` | 320 | 0.5 | Reef's own, beyond M3E: playful hops. The Pearl dropping into the lock screen and hopping, password shapes landing, the search growing up out of the bottom edge (bar on the left) |
| `effects-fast` | 3800 | 1 | Icon FILL, label weight on press, hover tint |
| `effects-default` | 1600 | 1 | Fades of panel content, color changes when a toggle turns on |
| `effects-slow` | 800 | 1 | Wallpaper-scheme crossfade, scrim in and out |

Damping here is the M3 damping ratio: 1 means no bounce, lower means more bounce. Reef damps the spatial springs a little more than M3E's own values (0.6, 0.8, 0.8 and 0.42), for a calmer shell that still overshoots.

### Implementing in Quickshell / QML
QML's built-in `SpringAnimation` uses different parameters, so pick one of two routes:

1. **A small spring helper** (recommended): one `QtObject` per animated value that integrates `x'' = -k(x - target) - c·x'` per frame (`FrameAnimation`), with `c = 2·ζ·√k` (mass 1). This gives the exact M3E feel and handles interruption naturally: a new target keeps the current velocity.
2. **Bezier approximations** with `Easing.BezierSpline`. Fine for simple cases, but they can't carry velocity across interruptions. Starting curves (tune by eye against the springs):

| Token | Duration | Curve |
| --- | --- | --- |
| `spatial-fast` | 350 ms | `0.42, 1.45, 0.21, 0.90` |
| `spatial-default` | 500 ms | `0.38, 1.12, 0.22, 1.00` |
| `spatial-slow` | 650 ms | `0.39, 1.18, 0.35, 0.98` |
| `effects-fast` | 150 ms | `0.31, 0.94, 0.34, 1.00` |
| `effects-default` | 200 ms | `0.34, 0.80, 0.34, 1.00` |
| `effects-slow` | 300 ms | `0.34, 0.88, 0.34, 1.00` |

The values in both tables live in `design/tokens.json` → `motion` (with the stagger step, content-fade delay and reduced-motion fade) and reach code only through the `Motion` singleton, multiplied by the **Animation speed** setting. Reef uses route 1: `components/Spring.qml` for numbers and `components/ColorSpring.qml` for colors; `components/MotionAnimation.qml` wraps the bezier fallback for simple `Behavior`s.

## Choreography rules

- **Shape follows content.** The Island never fades out and in to change mode: it morphs its width, height and corners with `spatial-default` while the old content fades out (`effects-fast`) and the new content fades in with a 50 ms delay.
- **Things come from where they live.** Search grows out of the Navigator cay, Tide panels slide in from their edge, the power menu replaces the Navigator cay's contents in place, and dropped files fly into the Shelf.
- **Stagger lists** by 20 ms per item, capped at 8 items.
- **Interruptible always.** Any animation can be retargeted mid-flight without a jump.
- **One hero per moment.** When the Island morphs into the Pearl, nothing else moves.

## Signature moments

| Moment | Motion |
| --- | --- |
| **Island → Pearl** (lock) | The resting Island drops from the top center, rounding into the Pearl's shape as it grows to `pearl-lock-size` on `spatial-bouncy`: it overshoots and bounces back, stretched along the fall and squashed as it lands (`pearl-squash`). The content inside fades in once it's nearly there. |
| **Lock: locked → password** | Each pill springs to its new place (`spatial-default`) and fades and pops in or out (`effects-default`, `spatial-bouncy` scale from 0.8), so the whole change is one interruptible motion. Minimal: you and the field pop up in the row; the power buttons (Pearl) fly in from the corner, or the activity (clock) slides over from the center; the weather and battery fade. Windowed: the middle window grows from 0.9 as the face recedes (the Pearl flies into your picture and hands over to it), then the side windows slide out from behind it on `spatial-bouncy`, the left `lock-window-stagger` after it, the right one after that. Going back runs it in reverse, all at once. |
| **Lock clock** | Every digit moves on its own (`spatial-bouncy`, none with Reduce motion). Coming up, they fall in one after another from `lock-clock-drop` of the size, stretching as they fall and squashing as they land. When one changes, the old digit puffs up and fades (`effects-fast`) as the new one pops up from half its size and hops `lock-clock-hop`; the others hop a little, less with distance. Typing the password nudges the next digit with each character; a wrong password shakes them alternately (`spatial-fast`). The minimal password leaves the clock where it is, its digits pulling `lock-clock-grab` tighter together. Unlocking lifts it away as it fades. |
| **Lock widgets** | Opening the windowed password pops the side windows' widgets in one after another (scale from 0.7, `spatial-bouncy`). Meters spring to each new reading (`spatial-default`). |
| **Below the Pearl** | The line under the locked Pearl fades in with the Pearl's content (`effects-default`) as it rises `space-4` into place on `spatial-bouncy`; it fades out twice as fast as the windows open, and with the content on unlock. |
| **Login screen** | The lock screen's motion, unchanged: SDDM runs the same LockSurface, Springs and specs (`sddm/`). The Pearl drops from where the Island would be (there's no bar yet, so the pills rise into place), and a right password plays the unlock before the session starts. |
| **Pearl alive** | Hops `pearl-hop` on the minute and when its activity changes; rocks `pearl-wobble` on a wrong password. All `spatial-bouncy` kicks, none with Reduce motion. |
| **Password shapes** | Each new shape pops up from below, spins in from `password-spin` and blooms from a circle into its shape (`spatial-bouncy`); its neighbours hop `password-hop`, less with distance, staggered. |
| **Island ↔ Notch** | Switching the style morphs the body's top corners square (or round), grows the notch fillets in from nothing and moves it to (or off) the top edge, all on one `spatial-default` spring. As a notch widens for an activity or a second one, a top bar's center cays slide aside with the same spring. |
| **Island hover reveal** (app open) | The Island hides up behind the top edge. A pointer at the top center for 150 ms drops it back down with `spatial-default` over the app, with `shadow-island`. It does not reserve space. |
| **Power menu** (Ctrl+Alt+Delete) | Navigator cay icons scale to 0 with `effects-fast`. The cay re-forms to fit the power actions (`spatial-default`), and the new icons pop in staggered. A `scrim` fades in behind. The Island becomes the Pearl: it leaves the top center as the pill and drops into the Pearl's place on `spatial-bouncy`, rounding into its shape; closing folds it back into the Island (`spatial-default`), which then shows again. |
| **Power → Lock** | Locking (or sleeping) from the power actions hands the Pearl to the lock screen: it carries on from where it is, keeping its shape and content, and lands at the lock screen's center on `spatial-bouncy`. Unlocking folds it into the Island. |
| **Coral speaking** | (Built in M8 as described, for listening too; see SURFACES.md → Coral → Voice.) The Pearl's outline is a shape driven by the audio: amplitude scales a set of radial waves (like a music-video audio orb), and the base shape morphs between cookie shapes on beats. `island-accent` glows at the peaks. When the reply finishes, the Pearl morphs into the chat card (`spatial-default`). |
| **Wrong password** | All typed shapes morph back to circles, then shake horizontally ±8px with `spatial-fast`, and the field tints `error-container` for 600 ms. |
| **Toggle on** | Squircle to pill (`spatial-fast`), fill to `primary-container` (`effects-default`), icon FILL 0→1 (`effects-fast`, as a crossfade from the outlined glyph to the filled one). |
| **Button groups** (press) | The pressed button widens by `press-grow` and the others in its row give up that width between them, all with `spatial-fast` (a small overshoot); its corners squash toward `radius-md`. On release everything springs back and the button morphs to its new on/off shape. Off with Reduce motion. |
| **Edit islands** | Rise out of the bottom edge one after another (`spatial-default`, staggered) as the bar slides off its edge with the same spring. A hovered island grows to show its name; an opened section grows its island in place into the section while the others keep their size and slide aside, the section's controls fading in (`effects-default`). A widget tile grows up and wide out of its island into its card above it (`spatial-default`, interpolating the tile's rect into the card's, corners `radius-md` → `radius-xl`), its content fading in once it's mostly open, and folds back into the tile. Edit cays crossfades the toggles into the cay editor (`effects-fast`) while the Bar island morphs; chips reflow around a dragged one (`spatial-default`), and a cay added, removed or folded for lack of room slides the bar's others into place while it fades in or out where it stands (`effects-default`). Added widgets spring after the pointer until put down. Wallpapers pop in staggered (`spatial-bouncy`, from 90% size); the strip springs to keep the selected one centered, and pictures blur in as they scroll under the island's sides. |
| **Status cay → quick menu** | The cay's width, height and corners spring to the menu's card (`spatial-default`) from its bottom edge; the items slide to their new places with the same spring; the menu fades in (`effects-default`) and crossfades when switching. On the left the column stretches with the cay, the unified backdrop bulges out around it and the cays in its group slide along, all on the same spring. |
| **App pages** | Changing page in an app's sidebar moves the `secondary-container` pill to the new row (`spatial-fast`); the old page fades out (`effects-fast`) and the new one fades in `content-fade-delay` later as it rises `space-2` (`spatial-default`). Cards in a new page stagger in. Dialogs grow from what opened them (`spatial-default`) over a `scrim` (`effects-slow`). |
| **Alarm ringing** | The Island opens into the Alarm activity as it opens for anything else; the Pearl hops `pearl-hop` on every `alarm-beat` (none with Reduce motion or with the Pearl's hop off); Stop or Snooze folds the Island again. A timer card ending turns `tertiary-container` and flashes `tertiary` twice (`effects-default`, `clock-flash` apart; not in Performance mode). |
| **Clock rings** | A timer's ring empties continuously; pausing freezes it, resuming continues it; +1 min springs the ring back (`spatial-default`). A running timer's card rounds from `radius-xl` to `radius-2xl` (`spatial-default`). The stopwatch's dot circles linearly (it is the time, so it moves with Reduce motion too); a lap drops into the list from the top (`spatial-bouncy`). |
| **Weather sky** | The sky's tones, sun and moon move with real time; a new condition or city crossfades layer by layer (`effects-slow`), particles thinning out rather than vanishing. Scrubbing the hourly strip drives the sky directly; releasing springs it back to now (`effects-slow` for color, `spatial-default` for the sun's position). Lightning flashes up on `effects-fast` and fades on `effects-slow`. Parallax follows the pointer on `spatial-slow`. With Reduce motion the sky is a still picture of the scene. |
| **Photos viewer** | A thumbnail grows into the viewer from its place in the grid (`spatial-default`, corners `radius-md` → 0) as the backdrop fades to `surface-container-lowest`; closing shrinks it back into its (possibly scrolled) place. Swiping between pictures carries the drag's velocity. The chrome fades (`effects-default`). |
| **Dive** | The scrim fades in (`effects-slow`) as the Dive bar drops from the top (`spatial-default`) and the cards pop in one after another (`spatial-bouncy` from 0.9, staggered); closing runs it back at twice the speed, pinned cards staying where they are while their headers fold away (`spatial-fast`). A dragged card springs after the pointer and to its snapped place when let go. |

## Reduce motion

When **Reduce motion** is on:
- Spatial springs become 150 ms crossfades with no overshoot. Nothing moves across the screen. (`Spring` snaps spatial values; the component crossfades. Effects springs still run.)
- Shape morphs become instant swaps under a crossfade.
- Coral's wave pulse becomes a gentle opacity breathe.
- The weather sky stands still (a picture of the scene); Dive's cards and the Photos viewer crossfade in place.
- Loading indicators keep animating (they communicate progress), but slower.
