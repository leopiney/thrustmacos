# Diagram 4: T-Flight to Xbox Input Mapping

## Purpose
Show how each physical input on the flight stick maps to a virtual Xbox controller input. The reader should immediately understand the translation layer.

## Layout
Two sides connected by arrows. Left side: T-Flight stick layout. Right side: Xbox controller layout.

---

## Left Side: Thrustmaster T-Flight Stick X

### Visual
A simplified top-down or isometric view of the T-Flight, with labeled callouts for each input:

**Axes:**
- **Stick X axis** (left-right tilt): labeled "X: 0-255, center 128"
- **Stick Y axis** (forward-back tilt): labeled "Y: 0-255, center 128"
- **Twist axis** (rotate stick): labeled "Rz: 0-255, center 128"
- **Throttle lever** (left side slider): labeled "Slider: 0-255"
- **Hat switch** (top of stick, 8-way): labeled "Hat: 0-7, center 15"

**Buttons:**
- **B1** (trigger): large button on stick
- **B2**: thumb button
- **B3, B4**: side buttons
- **B5, B6**: top base buttons
- **B9, B10**: lower base buttons
- **B11, B12**: small base buttons

Each input should have a colored dot or badge.

---

## Right Side: Xbox Controller

### Visual
A simplified Xbox controller outline with labeled inputs:

**Sticks:**
- **Left Stick X/Y**: left analog
- **Right Stick X**: right analog horizontal

**Triggers:**
- **LT (Left Trigger)**: left shoulder trigger
- **RT (Right Trigger)**: right shoulder trigger

**Buttons:**
- **A, B, X, Y**: face buttons
- **LB, RB**: bumpers
- **LS, RS**: stick clicks
- **View, Menu**: center buttons

**D-pad:**
- **Up, Down, Left, Right**: directional pad

---

## Mapping Arrows (left to right)

| T-Flight Input | Arrow | Xbox Output |
|---|---|---|
| Stick X axis | → | Left Stick X |
| Stick Y axis | → | Left Stick Y |
| Twist (left half, < 128) | → | LT (Left Trigger) |
| Twist (right half, > 128) | → | RT (Right Trigger) |
| Throttle lever | → | Right Stick X |
| B1 (trigger) | → | A |
| B2 | → | B |
| B3 | → | X |
| B4 | → | Y |
| B5 | → | LB |
| B6 | → | RB |
| B9 | → | Left Stick Click (LS) |
| B10 | → | Right Stick Click (RS) |
| B11 | → | View |
| B12 | → | Menu |
| Hat switch | → | D-pad (Up/Down/Left/Right) |

## Arrow styling
- Use color-coded arrows grouped by type:
  - **Blue arrows**: analog axes (sticks, triggers)
  - **Orange arrows**: buttons
  - **Green arrows**: hat switch / D-pad
- Each arrow should be labeled with the mapping (e.g., "X axis → Left Stick X")

## Style
- Clean, landscape orientation
- Both devices should be roughly equal size
- The arrows in the middle are the star of the diagram
- Color coding helps group related mappings
- Sans-serif labels, minimal clutter
