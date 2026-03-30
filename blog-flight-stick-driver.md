# I Built a macOS Driver to Play Flight Simulator with a Borrowed Joystick

There are moments in my life where experimenting with technology made me feel something in my guts. I was six or seven when I turned on a small electric engine by hooking some batteries with wires I found lying around the house. I was fourteen when I created one of my first videogames. I was twenty-one when I wired up brushless motors to a Raspberry Pi and got a quadcopter off the ground using Python for the first time.

It had been a long time since I felt that kind of joy building something for myself.

A friend lent me a Thrustmaster T-Flight Stick X. I pay for GeForce NOW so I can play graphically demanding games on my MacBook Pro without melting it. Microsoft Flight Simulator 2024 was sitting right there in my library, ready to go. One problem: GeForce NOW doesn't recognize flight sticks. It only speaks Xbox and PlayStation controllers.

So I did what any reasonable person would do. I spent a weekend building a macOS driver from scratch to make my operating system believe an Xbox controller was plugged in, when in reality it was a borrowed flight stick pulling the strings behind the scenes.

I had never written a single line of macOS native code. I had never built a driver. This is the story of how it went.

![Photo: Thrustmaster T-Flight Stick X plugged into a MacBook Pro on a desk](image-placeholder-hero)

## The Problem: Three Pieces That Refuse to Talk

The setup sounds simple. A USB flight stick. A cloud gaming service. A game that supports controllers. But here's the gap: GeForce NOW streams games from a remote GPU, and it only forwards input from devices it recognizes as standard gamepads. The T-Flight registers as a generic HID (Human Interface Device) joystick, not a gamepad. macOS sees it, but GeForce NOW ignores it entirely.

There's no remapping software that solves this on macOS. On Windows, you'd reach for vJoy or something similar. On Mac? Nothing. The only path forward: create a **virtual Xbox controller** that macOS and GeForce NOW both recognize, and feed it the flight stick's inputs in real time.

Simply put, I needed to trick my own operating system.

![Diagram: The gap. T-Flight sends HID joystick data, but GeForce NOW only accepts Xbox/PlayStation gamepad input. The missing piece in the middle is what we need to build.](image-placeholder-problem-gap)

## "I've Never Built a Driver Before"

I'm a software engineer. I've built web apps, backends, APIs, mobile apps. But I had never opened Xcode with the intention of building something that talks to the kernel. **DriverKit**, Apple's framework for writing drivers in user space (rather than the old, crash-the-whole-system kernel extensions), was my only option.

Here's what the documentation doesn't tell you: DriverKit is one of the most sparsely documented frameworks Apple ships. The WWDC sessions give you a high-level overview. The header files give you C++ class hierarchies. What you don't get is a guide that says "here's how to create a virtual HID device that registers as an Xbox controller, step by step." That guide doesn't exist.

So I read open-source projects. I studied Karabiner's virtual keyboard driver. I found a VirtualController project on GitHub. I reverse-engineered Apple's own HID descriptor expectations by looking at how DJI built their FPV controller driver. And I started building.

The architecture I needed looked like this:

```
T-Flight Stick X (USB)
  → Swift App (reads raw HID input)
    → UDP packet (localhost:12000)
      → C++ Daemon (forwards data)
        → DriverKit Extension (virtual Xbox controller)
          → macOS Game Controller framework
            → GeForce NOW
```

Five components. Three languages (Swift, C++, DriverKit C++). Two signing certificates. One weekend.

![Diagram: Full pipeline architecture. T-Flight USB to Swift App to UDP to C++ Daemon to DriverKit Extension to macOS GCController to GeForce NOW](image-placeholder-architecture-overview)

## The Journey: Seven Milestones, Countless Reboots

### Milestone 1: The App Runs

The first piece was straightforward. A Swift app using Apple's `IOKit` HID APIs to open the T-Flight and read raw input. Axes, buttons, hat switch. This part works well because Apple actually documents HID client APIs reasonably.

Within a few hours, I had a SwiftUI window showing real-time values: X axis, Y axis, twist, throttle lever, 12 buttons, and a hat switch. All updating live as I moved the stick.

Small win, but an important one. The data was flowing.

![Screenshot: ThrustMacos SwiftUI app showing live axis values and button states from the T-Flight stick](image-placeholder-app-first-run)

### Milestone 2: Stick Inputs Reach the App

Getting the raw bytes was one thing. Interpreting them correctly was another. The T-Flight reports axes as 0-255 unsigned values with 128 as center. The throttle lever uses a different HID usage (Slider, usage 0x36) than the main axes. The twist axis reports as Rz (usage 0x35). Each button maps to a specific bit in a button bitmap.

I built a raw debug panel showing every axis value and all 16 button states with their hex bitmask. This became essential later when nothing seemed to map correctly and I needed to see exactly what the stick was sending.

![Screenshot: Raw T-Flight Input debug panel showing all axes (X, Y, Twist, Throttle, Hat) with 0-255 values and 16 button ON/OFF indicators with hex bitmask](image-placeholder-raw-debug-panel)

### Milestone 3: The Virtual Controller Appears (The Hard Part)

This is where the real pain started. Getting a DriverKit extension to install, load, and present a virtual Xbox controller to macOS took more failed attempts than I care to count.

**The signing gauntlet.** DriverKit extensions must be code-signed. Not just any signature: `taskgated` (macOS's code signing enforcer) rejects ad-hoc signatures for DriverKit binaries. I created a self-signed "DriverKit Dev" certificate, which passes `codesign --verify` on disk. But then **AMFI** (Apple Mobile File Integrity) rejected it at runtime because AMFI uses its own trust cache, not the keychain.

The solution? Disable SIP (System Integrity Protection) and boot with `amfi_get_out_of_my_way=1`. Yes, that's the real boot argument name. Every time I needed to change this, it meant: shut down, hold the power button, boot into recovery, run a command, reboot. During the most frustrating stretches, I was rebooting every 15-20 minutes.

![Screenshot: macOS Recovery Mode terminal showing the boot-args command to disable AMFI. This screen became very familiar.](image-placeholder-recovery-mode)

**The architecture mistake.** My first driver design used a single-class architecture: one `IOUserHIDDevice` matched directly against `IOUserResources`. It compiled. It installed. And it failed immediately with `kIOReturnUnsupported` (0xe00002c7). No useful error message. Just a hex code.

After hours of reading Karabiner's source code and Apple's sparse DriverKit samples, I found the answer: you need a **two-class architecture**. A parent `IOService` (WheelerGamepadService) that matches against IOUserResources, and a child `IOUserHIDDevice` (WheelerGamepadDriver) that it creates dynamically. The parent is the anchor. The child is the virtual device.

![Diagram: Single-class architecture (fails) vs two-class architecture (works). Left side shows IOUserHIDDevice matched directly against IOUserResources with a red X. Right side shows IOService parent creating IOUserHIDDevice child with a green checkmark.](image-placeholder-two-class-architecture)

**The arm64e requirement.** DriverKit binaries must be compiled as `arm64e` (with pointer authentication), not regular `arm64`. The build system doesn't warn you about this. It just fails silently when the kernel tries to load the binary.

After fixing all three issues, I ran the deploy script one more time. Opened System Settings. Navigated to Game Controllers.

There it was: **"GamePad-1"**.

A virtual Xbox controller, visible to macOS, created entirely from code. I might have cheered out loud.

![Screenshot: macOS System Settings > Game Controllers showing "GamePad-1" listed as a connected controller](image-placeholder-gamepad1-system-settings)

### Milestone 4: Inputs Move in the Web Tester

Having a visible controller means nothing if data doesn't flow through it. The next step was connecting the Swift app to the daemon to the driver, end to end.

Three more bugs stood in the way:

**IOKit matched the wrong service.** `IOServiceMatching("IOUserService")` with a custom property returned Apple's dock serial driver instead of mine. The fix: use `IOServiceNameMatching("WheelerGamepadService")` to match by name directly.

**Permission denied.** The daemon couldn't open a connection to the driver because the dext had `allow-third-party-userclients` set to `false`, and the daemon binary was missing the `communicates-with-drivers` entitlement. Two entitlement files, both needed, neither documented together anywhere.

**One byte off.** The daemon's C struct for gamepad state was 14 bytes (compiler added padding). The driver expected 13 bytes (packed struct). `IOConnectCallStructMethod` returned `kIOReturnBadArgument`. The fix was adding `__attribute__((packed))` to one struct definition. One byte. Hours of debugging.

After all three fixes, I opened a web-based gamepad tester in Chrome. Moved the stick. The virtual Xbox controller's axes moved in the browser. Pressed buttons. They lit up.

The pipeline was alive.

![Video: Moving the T-Flight stick and pressing buttons while the HTML5 Gamepad Tester in Chrome shows the virtual Xbox controller axes and buttons responding in real time](video-placeholder-gamepad-tester-demo)

### Milestone 5: Getting the Mappings Right

A flight stick and an Xbox controller have very different layouts. Mapping them intuitively took several iterations:

![Diagram: Side-by-side comparison of T-Flight Stick X physical layout (labeled axes and buttons) mapped to Xbox controller layout with arrows showing which input becomes which](image-placeholder-mapping-diagram)

- Stick X/Y → Left analog stick
- Twist axis → Left/Right triggers (L2/R2)
- Throttle lever → Right analog stick X
- Buttons 1-4 → A, B, X, Y
- Buttons 5-6 → LB, RB (bumpers)
- Buttons 9-10 → Left/Right stick click
- Buttons 11-12 → View, Menu
- Hat switch → D-pad

The hat switch was particularly tricky. The T-Flight reports hat positions starting at 1 (up), but the HID spec uses 0 (up). My initial mapping had every direction off by one, and the default "center" value of 0 was constantly triggering D-pad Up.

I also discovered that Apple's `GCController` framework has an undocumented requirement: the right analog stick must use HID usages **Z (0x32) and Rz (0x35)**, not the more standard Rx (0x33) and Ry (0x34). If you use Rx/Ry, the framework simply ignores the right stick. No error. No warning. It just doesn't exist.

### Milestone 6: GeForce NOW Detects It, But Nothing Moves

This was the most deflating moment. I opened the GeForce NOW Mac app. It detected the controller. The UI showed "Controller connected." I launched a game, grabbed the stick, and... nothing. No input registered in the game whatsoever.

I spent time checking everything: HID descriptors, report formats, axis ranges. The virtual controller worked perfectly in every web-based tester I could find, and in macOS's own Game Controller settings. But GeForce NOW's native Mac app refused to forward the inputs.

![Screenshot: GeForce NOW native Mac app showing "Controller connected" status, but zero input response in-game](image-placeholder-gfn-native-no-input)

### Milestone 7: The Web Browser Saves the Day

On a hunch, I opened GeForce NOW in Chrome instead of the native app. Logged in. Launched the same game.

It worked.

The stick moved the camera. Buttons fired. The throttle controlled speed. Everything mapped correctly. Microsoft Flight Simulator 2024, running on a remote NVIDIA GPU, controlled by a borrowed flight stick through a virtual Xbox driver I built over the weekend.

The likely explanation: the GeForce NOW web client uses the browser's **Gamepad API**, which is more permissive than the native app's controller detection. The browser trusts macOS's `GCController` framework, which trusts the virtual device's HID descriptor, which reports as an Xbox 360 controller (VID `0x045E`, PID `0x028E`). The native app likely applies additional validation that our virtual device doesn't pass.

That feeling in my guts was back.

![Video: Playing Microsoft Flight Simulator 2024 on GeForce NOW via Chrome, controlling the aircraft with the T-Flight stick through the virtual Xbox driver. Stick movements translate to in-game camera and flight controls.](video-placeholder-msfs-gameplay)

![Screenshot: Chrome browser with GeForce NOW running MSFS 2024. The ThrustMacos app is visible in the background showing live input state.](image-placeholder-final-setup-desktop)

## The Architectural Pivot That Saved My Sanity

Halfway through the project, I hit a productivity wall. Every time I changed a button mapping or adjusted an axis curve, I had to:

1. Rebuild the DriverKit extension
2. Uninstall the old driver
3. Install the new one
4. Often reboot (because `sysextd` cached the old version)
5. Re-sign everything
6. Restart the daemon

This cycle took 5+ minutes per change. For tweaking button mappings, that's unbearable.

The fix was an architectural refactor. I moved **all** input mapping logic into the Swift app. The app now builds the exact 9-byte HID report that the virtual Xbox controller expects, and sends those raw bytes over UDP. The daemon just forwards them. The driver just passes them to `handleReport()`. No conversion. No mapping. Just dumb pipes.

The result? Mapping changes now only require rebuilding the Swift app, which takes seconds and requires zero reboots. The driver and daemon haven't been rebuilt since.

```
Before: App (semantic data) → Daemon (converts) → Driver (builds HID report)
After:  App (builds HID report) → Daemon (forwards) → Driver (passes through)
```

![Diagram: Before vs After architecture. Left side shows logic distributed across all three layers with "5+ min rebuild cycle" label. Right side shows all logic in the Swift app with daemon and driver as thin pass-throughs, labeled "seconds to rebuild, zero reboots".](image-placeholder-before-after-architecture)

This was the single most impactful decision of the entire project. Not because it changed what the system could do, but because it changed how fast I could iterate. And in a project where you're debugging by trial and error against undocumented APIs, iteration speed is everything.

## The Final Architecture

```
T-Flight HOTAS (USB HID)
  └── ThrustMacos App (Swift/SwiftUI)
        ├── Reads raw HID input via IOKit
        ├── Maps axes + buttons to Xbox layout
        ├── Builds 9-byte HID report
        └── Sends over UDP :12000
              └── WheelerGamepadDaemon (C++)
                    ├── Signed with DriverKit Dev certificate
                    └── Forwards raw bytes via IOKit user client
                          └── WheelerGamepadDriver (DriverKit .dext)
                                ├── WheelerGamepadService (IOService)
                                │     └── Creates child device
                                └── WheelerGamepadDriver (IOUserHIDDevice)
                                      ├── Xbox 360 VID/PID (045E:028E)
                                      ├── Reports as standard gamepad
                                      └── handleReport() passes raw bytes
                                            └── macOS GCController framework
                                                  └── GeForce NOW (Chrome)
                                                        └── MSFS 2024
```

![Infographic: Timeline of the project across 2 days and 13 commits. Day 1 covers signing, AMFI, arm64e. Day 2 covers two-class architecture, daemon connection, struct packing, mapping, GFN workaround. Key milestones and blockers marked along the way.](image-placeholder-project-timeline)

## What I Learned

**Apple's DriverKit documentation has gaps you could fly a plane through.** The two-class architecture requirement, the Z/Rz axis convention, the arm64e binary requirement, none of these are clearly documented. Open-source projects (Karabiner, VirtualController) were more valuable than any official resource.

**Signing and security are the real boss fight.** Writing the driver code was maybe 20% of the effort. Getting macOS to actually load and trust it was the other 80%. Code signing, entitlements, AMFI, SIP, `systemextensionsctl reset`, rebooting into recovery mode. This is the part that makes you question your life choices.

**Push logic to the fastest iteration layer.** The architectural pivot to dumb pipes wasn't clever engineering. It was survival. When your feedback loop is 5 minutes, you make fewer experiments and worse decisions. When it's 5 seconds, you try things, see what works, and converge faster.

**13 commits. 2 days. 8+ "completely broken" moments.** From code signing rejection to struct packing mismatches to undocumented HID requirements. Each problem required a different kind of fix: boot arguments, architecture redesigns, single-byte struct attributes, reverse-engineering other projects. There was no single skill that got me through. Just stubbornness and a willingness to read source code.

## How We Approach Unfamiliar Territory at Pento

This project captures something we see regularly in our client work at Pento.ai. Teams hit a wall where the solution requires going deep into unfamiliar territory: a new platform, a new framework, a domain they've never touched. The instinct is often to look for an off-the-shelf solution or to declare it out of scope.

Our approach is different. We break the unknown into small, verifiable milestones. We build the thinnest possible end-to-end pipeline first, then iterate. We push complexity to the layer where iteration is cheapest. And we treat debugging as a first-class activity, not a sign that something went wrong.

Whether it's building computer vision pipelines, integrating LLMs into production workflows, or yes, writing a macOS driver to play Flight Simulator with a joystick, the methodology is the same. Scope it. Build it thin. Iterate fast. Ship it.

If your team is facing a technical challenge that feels outside your core expertise, [we'd love to compare notes](https://pento.ai).

## The Plane Flies

The borrowed T-Flight Stick X sits on my desk, plugged into my MacBook. When I launch Chrome, open GeForce NOW, and start Microsoft Flight Simulator, it just works. The virtual Xbox controller appears. The axes respond. The buttons map. The plane flies.

It took a weekend, a lot of reboots, and a journey through parts of macOS I never expected to visit. But there's something deeply satisfying about solving a problem that nobody else has solved for your specific platform, with your specific hardware, for your specific use case. The same feeling as wiring batteries to a motor at seven, or watching a quadcopter lift off code you wrote at twenty-one.

Sometimes the only tool that does what you need is the one you build yourself.
