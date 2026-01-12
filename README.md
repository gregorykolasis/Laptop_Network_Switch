# NetworkSwitch - Network Priority Manager

A Windows utility to control which network adapter handles your internet traffic. Perfect for sharing your mobile hotspot (5G/4G WiFi) through Ethernet to other devices.

## Use Case: Share Mobile Hotspot via Ethernet

When you connect your PC to both:
- **WiFi** (connected to your phone's 5G hotspot for internet)
- **Ethernet** (connected to another device/router for LAN)

Windows may route internet traffic through the wrong adapter. This tool forces your preferred adapter to be the primary internet connection.

---

## Requirements

- Windows 10/11
- **Administrator privileges** (required to modify routing tables)

---

## Files

| File | Purpose |
|------|---------|
| `NetworkSwitch.bat` | Main launcher - double-click this |
| `ChoosePrimaryNework.ps1` | PowerShell script with the logic |
| `NetworkPreference.json` | Stores your last selection |

---

## How to Use

### Step 1: Run as Administrator

1. Right-click `NetworkSwitch.bat`
2. Select **"Run as administrator"**

### Step 2: Interactive Mode (First Time)

The script will display:
- Current routing status
- List of active network adapters

```
Active network adapters:
  [0] Name: Ethernet  (InterfaceIndex: 5)
  [1] Name: Wi-Fi  (InterfaceIndex: 12)
```

**Select your adapters:**

1. **PRIMARY (Internet)**: Enter the number of the adapter connected to the internet
   - Example: Select `Wi-Fi` if it's connected to your phone's 5G hotspot

2. **SECONDARY (LAN-only)**: Enter the number for local network only (or press Enter to skip)
   - Example: Select `Ethernet` if you want it for local devices only

### Step 3: Automatic Mode (Subsequent Uses)

Once configured, run with the `auto` parameter to quickly reapply your saved settings:

```cmd
NetworkSwitch.bat auto
```

Or create a shortcut with the `auto` argument for one-click switching.

---

## What It Does

1. **Sets Interface Metrics**
   - Primary adapter: Metric 10 (highest priority)
   - Secondary adapter: Metric 50 (lower priority)

2. **Removes Conflicting Routes**
   - Deletes default gateway routes from non-primary adapters
   - Ensures all internet traffic goes through your chosen adapter

3. **Saves Your Preference**
   - Stores selection in `NetworkPreference.json`
   - Allows quick reapplication with `-Auto` flag

---

## Example Scenario

**Goal:** Use phone's 5G hotspot for internet, share it to devices via Ethernet

| Adapter | Connection | Role |
|---------|------------|------|
| Wi-Fi | Phone 5G Hotspot | PRIMARY (Internet) |
| Ethernet | Router/Device | SECONDARY (LAN only) |

**Steps:**
1. Connect PC to phone hotspot via WiFi
2. Connect PC to router/device via Ethernet
3. Enable Internet Connection Sharing (see below)
4. Run `NetworkSwitch.bat` as admin
5. Select Wi-Fi as PRIMARY (0 or 1 depending on list)
6. Select Ethernet as SECONDARY
7. Done - Internet flows through WiFi, shared to Ethernet

---

## Enable Internet Connection Sharing (ICS)

**Required** to share your WiFi internet through Ethernet to a router or other devices.

### Setup Steps

1. Press `Win + R` → type `ncpa.cpl` → press Enter
2. Right-click your **Wi-Fi** adapter → select **Properties**
3. Go to the **Sharing** tab
4. Check **"Allow other network users to connect through this computer's Internet connection"**
5. In the dropdown below, select your **Ethernet** adapter
6. Click **OK**

### Network Diagram (Agios Athanasios Home Setup)

```
    Phone (5G Mobile Data)
            |
        [Hotspot]
            |
          Wi-Fi
            ↓
    ┌──────────────┐
    │    Your PC   │
    │  (ICS Host)  │
    └──────────────┘
            ↓
        Ethernet
            |
    ┌──────────────┐
    │    Router    │
    └──────────────┘
            |
     ┌──────┴──────┐
     ↓      ↓      ↓
   Device Device Device
   (Home network)
```

### Important Notes

- **ICS assigns a static IP**: Windows sets your Ethernet adapter to `192.168.137.1`
- **Router connection**: Connect your PC's Ethernet to the router's **WAN/Internet port** (not LAN)
- **Router mode**: Set your router to **DHCP client** or **Dynamic IP** mode on its WAN settings
- **ICS persists**: Once enabled, ICS stays on until you disable it (survives reboots)

### Router Configuration

Your router should be configured with:

| Setting | Value |
|---------|-------|
| WAN Connection Type | DHCP / Dynamic IP |
| WAN Port | Connected to your PC's Ethernet |
| LAN IP | Any subnet except 192.168.137.x |

---

## Troubleshooting

### ICS Not Working / No Internet on Router

- Verify ICS is enabled on the **Wi-Fi** adapter (not Ethernet)
- Ensure Ethernet cable goes to router's **WAN port**, not LAN
- Check router is set to DHCP/Dynamic IP mode
- Restart both PC and router after enabling ICS

### Router Gets IP but No Internet

- Run `NetworkSwitch.bat` to ensure WiFi is the primary adapter
- Check your phone's hotspot is active and has data
- Try disabling and re-enabling ICS

### "No IPv4 default route" Warning
- The selected primary adapter has no gateway configured
- Ensure your WiFi is connected to the hotspot and has received an IP address
- The script will attempt a DHCP renew automatically

### Internet Not Working After Running
- Verify the primary adapter actually has internet access
- Check that your phone hotspot is active and connected
- Run the script again and verify the correct adapter is selected

### Changes Don't Persist After Reboot
- Windows resets routing on restart
- Run `NetworkSwitch.bat auto` after each boot
- Or add it to Task Scheduler to run at startup

---

## Creating a Startup Task (Optional)

To automatically apply settings at boot:

1. Open **Task Scheduler**
2. Create Basic Task > Name it "NetworkSwitch"
3. Trigger: "When I log on"
4. Action: Start a program
5. Program: `C:\Users\LAPGregory\Desktop\NetworkSwitch\NetworkSwitch.bat`
6. Arguments: `auto`
7. Check "Run with highest privileges"

---

## Quick Reference

| Command | Description |
|---------|-------------|
| `NetworkSwitch.bat` | Interactive mode - choose adapters |
| `NetworkSwitch.bat auto` | Auto mode - reapply saved settings |
