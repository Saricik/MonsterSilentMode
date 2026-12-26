<p align="center">
  <img src="assets/logo.png" alt="Monster Silent Mode Logo" width="128" />
</p>

<h1 align="center">Monster Silent Mode</h1>

<p align="center">
  A lightweight, open-source, fully reversible one-click toggle between <strong>Silent (Max Battery Life)</strong> and <strong>Performance</strong> modes for Monster Notebook and compatible Clevo / Windows 11 laptops.
</p>

---

## Features

- **One-Click Toggle & Auto-Renaming Shortcut:** Click the Desktop shortcut to switch modes. Its name automatically updates between **`Silent`** and **`Performance`** *(keeping its exact Desktop position and custom icon)*.
- **Automatic Confirmation Handling:** Suppresses the Monster Control Center *"Disable NVIDIA GPU?"* confirmation prompt cleanly; if a different firmware build still shows the dialog, a scoped Win32 safety net clicks the GPU-off option and **OK** automatically.
- **True Hardware GPU Power-Off:** On supported Monster / Clevo (Control Center 4.0) laptops, uses the official local service commands to disconnect power to the discrete GPU completely (**0 RPM fan**), instead of only disabling the driver.
- **Dedicated `Monster Silent Battery` Power Plan:** Creates its own separate, optimized battery power plan — **Windows' built-in `Balanced` plan is never modified**. Switching back to Performance restores your previous power plan automatically.
- **Universal Hardware Compatibility (No Hardcoded IDs):**
  - Dynamically discovers NVIDIA / AMD / Intel GPUs *(refuses to disable the discrete GPU unless an active integrated GPU is present, preventing black screens)*.
  - Dynamically detects your display's supported refresh rates *(165 Hz, 144 Hz, 240 Hz, 300 Hz, 120 Hz → 60 Hz or lowest supported rate ≥ 48 Hz)* and restores your exact previous rate on toggle back.
  - Falls back smoothly to **Universal Windows Mode** on non-Clevo / TongFang Monster or other Windows 11 laptops.
- **Privacy First:** Zero internet connections, zero telemetry, zero downloaded third-party binaries. Pure, readable PowerShell.

---

## Installation (2 Steps)

1. Click **Code → Download ZIP** and extract the archive to a permanent folder *(for example, `C:\MonsterSilentMode`)*.
2. Double-click **`Install.bat`** and approve the Windows Administrator (UAC) prompt.

Setup automatically creates the separate **`Monster Silent Battery`** power plan and adds the **`Performance`** *(or **`Silent`**, if already in quiet mode)* shortcut with the custom green M icon to your Desktop.

> **Notes:**
> - Keep the extracted folder in place so the Desktop shortcut can access the script and icon.
> - Because downloaded ZIP files are marked by Windows, SmartScreen may show a prompt when launching `Install.bat` — click **More info → Run anyway** (or right-click the ZIP → **Properties → Unblock** before extracting).
> - Run from a Windows Administrator account (or enter Administrator credentials at the UAC prompt). On standard non-admin accounts, per-user settings (`HKCU`) should match the account using the Desktop shortcut.

---

## Compatibility Tiers

| Tier | Laptops | Behavior |
|---|---|---|
| **1 — Full Support** | Monster / Clevo laptops using Control Center 4.0, `FnKey`, and `CCDCHUService` | Official Quiet/Performance switch + popup suppression/auto-confirm + hardware GPU power-off (0 RPM fan) |
| **2 — Partial Support** | Clevo laptops with `InsydeDCHU` but without `cc30wk.exe` | Control Center mode command + safe `pnputil` GPU fallback if needed |
| **3 — Universal Mode** | TongFang-chassis Monster or other Windows 11 laptops | Safe `pnputil` GPU toggle (when an active iGPU is present) + dedicated power plan + refresh rate & Windows tweaks |

---

## `Monster Silent Battery` Power Plan Settings

Applied **only** to the dedicated `Monster Silent Battery` plan — the built-in `Balanced` plan is never touched.

| Setting | On Battery (DC) | Plugged In (AC) | Purpose |
|---|---|---|---|
| Processor Boost (`PERFBOOSTMODE`) | Disabled (`0`) | Efficient Enabled (`3`) | Eliminates unnecessary clock spikes, heat, and fan noise |
| Max Processor State (`PROCTHROTTLEMAX` / `PROCTHROTTLEMAX1`) | `60%` | `75%` | Lower power draw on both E-cores and hybrid Intel P-cores while on battery |
| Min Processor State (`PROCTHROTTLEMIN` / `PROCTHROTTLEMIN1`) | `5%` | `5%` | Allows lowest idle clocks across core classes |
| Energy Performance Preference (`PERFEPP` / `PERFEPP1`) | `90%` | `75%` | Favors efficiency on Intel P/E cores and AMD CPUs |
| System Cooling Policy | Passive (`0`) | Passive (`0`) | Throttles slightly before spinning up fans |
| PCIe ASPM | Max Power Savings (`2`) | Max Power Savings (`2`) | Saves idle power across NVMe, Wi-Fi, and GPU links |
| Wireless Adapter Power Saving | Max Power Saving (`3`) | — | Reduces Wi-Fi adapter draw |
| USB Selective Suspend | Enabled (`1`) | — | Suspends idle USB devices |
| Intel Graphics Power Plan | Max Battery Life (`0`) | — | Reduces iGPU draw (silently skipped on AMD systems) |
| Windows Energy Saver | `100%`, Aggressive (`1`) | — | Throttles background sync, Store, and update tasks on battery |
| Desktop Slideshow / Video | Paused / Power Saving | — | Lowers background media and compositor load |
| Wake Timers | Disabled (`0`) | — | Prevents unnecessary wake-ups |
| Display / Sleep Timeout | 3 min / 10 min | — | Saves battery when idle |

*Settings not supported by a given CPU/platform (e.g., Intel Graphics on AMD laptops) are skipped silently without error. Custom edits you make to `Monster Silent Battery` (such as screen/sleep timeouts) are preserved across toggles unless you reset them with `-ResetPlan`.*

In addition, Silent Mode restricts **background Microsoft Store (UWP) apps** and disables **Windows transparency effects**. Returning to Performance Mode restores their exact previous values from `state.json`.

---

## CLI Usage

Run directly from PowerShell:

```powershell
# Show detected GPUs, compatibility tier, power plan, and supported refresh rates
.\MonsterSilentMode.ps1 -Status

# Preview actions without modifying any system settings
.\MonsterSilentMode.ps1 -DryRun -TargetMode Silent
.\MonsterSilentMode.ps1 -DryRun -TargetMode Performance

# Reset the dedicated 'Monster Silent Battery' power plan back to recommended defaults
.\MonsterSilentMode.ps1 -EnsurePlanOnly -ResetPlan
```

---

## Privacy & Security

- Zero network or internet activity; collects no telemetry or user data.
- Contains no third-party executables; everything is transparent PowerShell code.
- Only modifies 2 reversible per-user (`HKCU`) registry settings; never touches Defender, Firewall, or security policies.
- Requires Administrator (UAC) elevation solely to switch power plans and manage the discrete GPU.

---

## Uninstallation

Double-click **`Uninstall.bat`**:
1. Restores **Performance Mode** and previous settings if currently in Silent Mode.
2. Deletes the dedicated **`Monster Silent Battery`** power plan *(leaves `Balanced` untouched)*.
3. Removes the Desktop shortcut and local `state.json` / `history.log` files.
4. You can then safely delete the folder.

---

## License

Licensed under the [MIT License](LICENSE).

---

> **Note:** Developed with AI-assisted coding and tested on real **Monster Tulpar T6 V3.3** hardware.
