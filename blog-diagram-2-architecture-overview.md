# Diagram 2: Full Pipeline Architecture

## Purpose
Show the complete data flow from physical stick to cloud game. This is the "big picture" diagram that readers will reference throughout the post.

## Layout
Horizontal flow, left to right, with 6 stages. Each stage is a rounded box connected by arrows.

## Elements (left to right)

### Stage 1: T-Flight Stick X
- Icon: joystick silhouette
- Label: **"T-Flight Stick X"**
- Subtitle: "USB HID"
- Color: gray (physical hardware)

### Stage 2: ThrustMacos App
- Icon: macOS app window or Swift bird logo
- Label: **"ThrustMacos App"**
- Subtitle: "Swift / SwiftUI"
- Bullet points inside or below the box:
  - "Reads raw HID input"
  - "Maps to Xbox layout"
  - "Builds 9-byte HID report"
- Color: blue (Swift / app layer)

### Stage 3: WheelerGamepadDaemon
- Icon: terminal/CLI icon
- Label: **"Daemon"**
- Subtitle: "C++ process"
- Bullet point: "Forwards raw bytes"
- Color: dark blue or purple (system process)

### Stage 4: DriverKit Extension
- Icon: gear/kernel icon
- Label: **"DriverKit .dext"**
- Subtitle: "Virtual Xbox Controller"
- Bullet points:
  - "Xbox 360 VID/PID"
  - "handleReport() passthrough"
- Color: dark purple or indigo (driver layer)

### Stage 5: macOS
- Icon: Apple logo or macOS icon
- Label: **"macOS"**
- Subtitle: "GCController framework"
- Bullet point: "Sees a real Xbox gamepad"
- Color: light gray (OS layer)

### Stage 6: GeForce NOW
- Icon: cloud or NVIDIA-style icon
- Label: **"GeForce NOW"**
- Subtitle: "Chrome browser"
- Bullet point: "MSFS 2024"
- Color: green (destination / success)

## Arrows between stages
1. T-Flight → App: **"USB HID events"**
2. App → Daemon: **"UDP :12000"** (label the protocol)
3. Daemon → Dext: **"IOKit user client"**
4. Dext → macOS: **"HID report injection"**
5. macOS → GFN: **"Gamepad API"**

## Additional details
- Below the main flow, add a subtle annotation bracket spanning stages 3-4 labeled: **"Dumb pipes (no logic)"**
- Below stages 2, add a subtle annotation: **"All mapping logic lives here"**

## Style
- Clean horizontal pipeline
- Each box slightly different color to show the layer transition
- Arrows should be solid with protocol labels
- Light background, sans-serif text
- Should feel like a technical architecture diagram but accessible, not overwhelming
