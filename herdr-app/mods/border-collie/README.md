# Border collie

Two dogs in the sidebar. They act on the state of the agents. `main.js` holds the behavior, `clips.js` the clip data.

| Agents | Black | Brown |
|---|---|---|
| working | stalks low and slow, drops flat | stalks low, creeps forward with lighter steps |
| blocked | stares, taps with a paw | barks |
| done | shakes off, sits and waits | play bow, sits and waits |
| idle | watches, yawns; sleeps after 4 min | restless, scratches; sleeps after 2.5 min |

With both dogs shown, Black stays with the flock while an agent works. Brown comes to you for a blocked or done agent.
A dog leaves a clip only at a step that shows the rest pose. To react soon, it plays faster to that step. The creep repeats one stride (`loop`) a few times. More working agents make the walk slightly brisker. The dogs never trot or run.

Click or Command Y: go to the agent that needs you, and praise the dogs. Hover on a sitting dog: paw. Shift-click: change dogs.

## Dome and wires

`dome-back.svg` is the far glass. `dome-front.svg` is the sheen, the rim and the floor. The dogs are between them.
A wire goes from the floor to each agent that works. It grows when the agent starts and goes back when it stops.
This mod draws the wires to the sidebar's right edge. `spaces-agents` draws the rest and owns the state, `shared("wires")`.
Three more wires go from the floor to the lamp on top of the dome (`bulb-off.svg`, `bulb-on.svg`, `bulb-glow.svg`). Each working agent makes it brighter.
`wires.js` is the same file in both mods. Change both copies.

## Make the clips again

1. Key art: GPT Image 2.6 on Higgsfield, from photos of the real dogs. Poses: lie, sit, crouch, paw, sleep.
2. Motion: Seedance 2.6 on Higgsfield, `omni_reference`, on a #00B140 background. Key art is the start and end image. Footage of real collies is the motion reference.
3. `uv run --with numpy --with opencv-python-headless --with pillow python tools/build.py <vid dir> <mod dir>`. Name the videos `<coat>_<clip>.mp4`. Put `<coat>_sit.png` in `<vid dir>/../grn`.

The videos are in the Higgsfield library (2026-12-29). No dog has a `patsit` clip: when you praise a sitting dog, Black gives a paw and Brown plays `happy`.

## Motion references

- "Border Collie Meg 12months working/training", David Nevin, https://www.youtube.com/watch?v=vsklYCvacA8, CC BY: stalk, creep, drop, rise.
- Mixkit 50679, Mixkit License: lie to sit.
