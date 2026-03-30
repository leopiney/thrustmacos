# Diagram 3: Single-Class vs Two-Class DriverKit Architecture

## Purpose
Show why the first driver architecture failed and what the correct pattern looks like. This is the key technical insight of the entire project.

## Layout
Two side-by-side panels. Left panel labeled "WRONG", right panel labeled "CORRECT".

---

## Left Panel: Single-Class Architecture (Fails)

### Title
**"Single-Class Architecture"** with a red X or red "FAILS" badge

### Diagram (top to bottom tree)

```
IOUserResources
    │
    ▼
IOUserHIDDevice
(WheelerGamepadDriver)
```

- IOUserResources: gray rounded box at the top
- Arrow down to IOUserHIDDevice: labeled "direct match"
- IOUserHIDDevice box: red border or red-tinted background
- Below the box, an error callout:
  - **"kIOReturnUnsupported (0xe00002c7)"**
  - "AppleUserHIDDevice refuses to start"

### Visual cues
- Red tones, red X icon
- Dashed or broken connection line
- The IOUserHIDDevice box should look "rejected" (red border, crossed out)

---

## Right Panel: Two-Class Architecture (Works)

### Title
**"Two-Class Architecture"** with a green checkmark or green "WORKS" badge

### Diagram (top to bottom tree)

```
IOUserResources
    │
    ▼
WheelerGamepadService (IOService)
    │
    ├──▶ WheelerGamepadDriver (IOUserHIDDevice)
    │         └── Virtual Xbox Controller
    │              └── macOS GCController
    │
    └──▶ WheelerGamepadUserClient (IOUserClient)
              └── Daemon connects here
```

- IOUserResources: gray box at top
- Arrow down to WheelerGamepadService: labeled "matches via IOUserService"
- WheelerGamepadService: blue/green box, labeled **"Parent (IOService)"**
- Two child arrows branching out:
  - Left/main branch → WheelerGamepadDriver: green box, labeled **"Child (IOUserHIDDevice)"**
    - Sub-label: "Created via Create() call"
    - Below it: "Virtual Xbox Controller" → "GCController framework"
  - Right branch → WheelerGamepadUserClient: lighter box, labeled **"User Client"**
    - Sub-label: "Daemon connects here"

### Visual cues
- Green tones, green checkmark icon
- Solid connection lines
- The parent-child relationship should be visually clear (parent creates child)

---

## Key annotation
Between the two panels, or below them, a note:
> "The parent IOService is the anchor. It matches against IOUserResources and dynamically creates the IOUserHIDDevice child. This pattern is used by Karabiner-Elements and other virtual HID device projects."

## Style
- Side-by-side comparison, equal sizing
- Left side: red/error palette
- Right side: green/success palette
- Tree-style layout with clear parent-child hierarchy
- Sans-serif, clean lines
- Should be immediately readable: left = bad, right = good
