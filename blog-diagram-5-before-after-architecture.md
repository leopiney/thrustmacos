# Diagram 5: Before vs After Architectural Pivot

## Purpose
Show why moving all mapping logic to the Swift app was the most impactful decision of the project. The key insight: iteration speed determines project velocity when debugging against undocumented APIs.

## Layout
Two rows or two side-by-side panels. Top/left = "Before", bottom/right = "After".

---

## Panel 1: Before (Logic Distributed)

### Title
**"Before: Logic in Every Layer"** with a slow/warning icon (clock, snail, or orange badge)

### Diagram
Three boxes in a horizontal flow:

```
┌─────────────────┐     ┌──────────────────┐     ┌─────────────────────┐
│   Swift App     │ ──▶ │    C++ Daemon     │ ──▶ │   DriverKit .dext   │
│                 │     │                   │     │                     │
│ • Read HID      │     │ • Convert struct  │     │ • Build HID report  │
│ • Send semantic  │     │ • Remap values    │     │ • Inject to system  │
│   GamepadState  │     │ • Pack bytes      │     │ • Define descriptor │
└─────────────────┘     └──────────────────┘     └─────────────────────┘
```

- Each box has a colored bar or fill showing "has logic" (e.g., orange/red fill)
- Below the flow, a rebuild cycle annotation:

**"To change a button mapping:"**
1. Rebuild dext (C++ compile)
2. Uninstall old driver
3. Install new driver
4. Reboot (sysextd caches old version)
5. Re-sign everything
6. Restart daemon

- Big red label: **"5+ minutes per change"**
- Optional: a circular arrow icon suggesting the painful loop

---

## Panel 2: After (Dumb Pipes)

### Title
**"After: App Owns All Logic"** with a fast/success icon (lightning bolt, green badge)

### Diagram
Three boxes in a horizontal flow, but daemon and driver are visually thinner/lighter:

```
┌─────────────────────┐     ┌───────────┐     ┌───────────┐
│     Swift App       │ ──▶ │  Daemon   │ ──▶ │   .dext   │
│                     │     │           │     │           │
│ • Read HID          │     │ • Forward │     │ • Forward │
│ • Map to Xbox       │     │   bytes   │     │   bytes   │
│ • Build 9-byte      │     │           │     │           │
│   HID report        │     │ (no logic)│     │ (no logic)│
└─────────────────────┘     └───────────┘     └───────────┘
       ████████                  ░░░░              ░░░░
       ALL LOGIC              DUMB PIPE          DUMB PIPE
```

- Swift App box: large, fully colored (blue/green), labeled "All logic here"
- Daemon box: small, lightly filled or hollow, labeled "Dumb pipe"
- Dext box: small, lightly filled or hollow, labeled "Dumb pipe"
- Below the flow:

**"To change a button mapping:"**
1. Edit Swift code
2. Cmd+R (build & run)

- Big green label: **"Seconds. Zero reboots."**

---

## Bottom annotation (spanning both panels)
> "The driver and daemon haven't been rebuilt since this refactor. Every mapping change, axis adjustment, and bug fix since then has been a Swift-only rebuild."

## Visual emphasis
- The contrast should be dramatic:
  - Before: three equally heavy boxes, long numbered list, red timing
  - After: one heavy box + two thin boxes, two-step list, green timing
- Consider using a physical size difference: the "after" daemon and dext boxes should be noticeably smaller than the "before" versions

## Style
- Clean comparison layout
- Red/orange palette for "before", green/blue palette for "after"
- The rebuild cycle lists are important (they tell the story of frustration vs relief)
- Sans-serif, technical but readable
