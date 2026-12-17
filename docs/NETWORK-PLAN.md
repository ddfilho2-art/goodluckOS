# GA36 Network and USB Connectivity Plan

Status: investigation started  
Target hardware: GA36-MB V1.2, Allwinner A33 Gecko, Panel 1  
Development base: `release/ga36-panel1-recovery`  
Working branch: `feature/ga36-usb-wifi-panel1`

## User requirement

Provide both connection methods in the same GoodLuckOS installation:

1. USB Wi-Fi adapter (USB host mode).
2. Internet shared from a Windows/Linux/macOS computer over the USB OTG cable (USB gadget/network-device mode).

The user also wants the system to retain normal file transfer (MTP) where hardware permits.

## Findings confirmed from upstream source

- Upstream GoodLuckOS already implements USB networking using the USB CDC NCM gadget function.
- `usb-mode.sh network` switches the OTG gadget from MTP to NCM; `usb-mode.sh mtp` switches it back.
- In NCM mode, the console uses `usb0`, normally `192.168.36.1/24`, and BusyBox `udhcpd` offers `192.168.36.2` to the computer.
- A separate `udhcpc` client script can acquire an address, route and DNS from a computer/phone sharing its internet connection while preserving the console's static `192.168.36.1` address.
- The upstream System Settings UI already has a Files (MTP) / Network selector and displays the address assigned by the computer.
- Upstream documents that MTP and NCM cannot run together on this A23/A33 OTG controller because the composite functions exceed the available IN endpoint budget.
- The experimental Buildroot defconfig in `dev/mesa-softpipe` includes Dropbear and the MTP daemon, but does not currently enable a complete Wi-Fi client userspace stack such as `wpa_supplicant` and `iw`.

## Kernel and Device Tree review (Panel 1 recovery branch)

The Panel 1 kernel artifact used by the tested recovery package was built successfully in Actions run `49883971740` (artifact `ga36mb-a33-panel1-kernel-linux-7.3.8`, SHA-256 `9b4351c867beb08d66d319507f7f6dea758a1c20c3ad0402c2093167523ff518`). Its manifest pins Linux v7.3.8 and source commit `b893e00fed26028929fa9f7c6bf73aea886d7507`. The package workflow verifies this manifest before assembling the recovery ZIP.

The separate Panel 1 kernel build branch was inspected:

- Its Dockerfile pins stable Linux **v7.3.8** and starts from `sunxi_defconfig`.
- It explicitly enables `CONFIG_USB_MUSB_HDRC`, `CONFIG_USB_MUSB_SUNXI`, `CONFIG_USB_MUSB_DUAL_ROLE`, `CONFIG_PHY_SUN4I_USB`, EHCI/OHCI host controllers, and USB ConfigFS gadget support.
- It explicitly enables the ConfigFS ACM, FunctionFS and NCM functions, which are the kernel pieces required by the existing serial + MTP/NCM gadget design.
- The A33 device tree includes the common GA36-MB DTSI, where `&usb_otg` is `dr_mode = "otg"`, the USB PHY uses the PH8 ID-detect GPIO and the USB power-supply node, and EHCI/OHCI are enabled.
- The A23 DTSI contains additional AXP223/VBUS details. Those A23-specific changes must not be copied into the user's A33 Gecko device tree without evidence.
- Important source-tree mismatch: the release branch's checked-in `kernel/Dockerfile` still says Linux v7.2.9, while the approved recovery package downloads the separately built v7.3.8 artifact from run `49883971740`. The new feature branch must use the v7.3.8 kernel build source/workflow when creating any replacement kernel; it must not silently rebuild the older v7.2.9 Dockerfile.
- The kernel Dockerfile does not explicitly enable a set of Wi-Fi chipset drivers. The final generated kernel `.config` still needs inspection before deciding which drivers are missing.

This is evidence that the current Panel 1 kernel build intends to support dual-role USB and NCM gadget mode. It is not proof that the GA36-MB A33 Gecko board's OTG port enumerates correctly in host or device mode.

## Hardware risk / blocker

A separate GA36-MB A33 Rhododendron report describes the OTG port not being enumerated by Windows. Another GA36-MB V1.2 report describes broader OTG host/device failures on an A23 variant. These reports do not prove that this user's A33 Gecko board has the same fault, but they show that enabling software packages alone is insufficient.

The user's own earlier tests also reported that USB Network/MTP did not work. Therefore, no change that forces a USB role, VBUS GPIO, PHY, or Device Tree setting may be made before collecting a read-only diagnostic report and verifying the exact Panel 1 hardware configuration.

## Intended operating modes

The OTG port is a single dual-role port, so the initial design uses mutually exclusive modes:

- **Files (MTP):** USB device/gadget mode, FunctionFS MTP.
- **Internet by USB cable:** USB device/gadget mode, CDC NCM; the computer shares its internet connection.
- **Wi-Fi USB adapter:** USB host mode; the OTG port powers/enumerates a supported Wi-Fi adapter.

Do not promise simultaneous Wi-Fi-host and USB-gadget operation on the same physical OTG port. Do not remove serial console support without a tested fallback.

## Implementation phases

### Phase 0 — Read-only diagnosis (started)

- Collect SoC, board and Device Tree identity.
- Inspect UDC state, USB enumeration, role/VBUS indicators and kernel messages.
- Inspect existing gadget mode and logs.
- Inspect network interfaces, routes, kernel modules, firmware and available network utilities.
- Do not collect Wi-Fi scan results, SSIDs, passwords or saved credentials.
- Do not modify the running system.

Diagnostic helper: `GA36_NETWORK_DIAGNOSE.sh`.

### Phase 1 — Validate USB gadget/NCM on the user's Panel 1

- Confirm the controller appears under `/sys/class/udc`.
- Confirm the gadget binds and Windows enumerates the NCM network adapter.
- Confirm `usb0` link state and DHCP.
- Verify internet sharing from Windows 10 22H2.
- Preserve MTP as a separate selectable mode.
- If enumeration fails, investigate PHY/role/VBUS/Device Tree and kernel logs before changing gadget code.

### Phase 2 — Validate USB host mode

- Confirm the A33 OTG controller can enter host mode on this board.
- Confirm VBUS power and USB device enumeration with a known-good, externally powered hub if required.
- Test a generic USB storage/HID device before Wi-Fi.
- Do not assume the existence of a host controller node means host mode is operational.

### Phase 3 — Wi-Fi support

- Add only the required userspace packages after verifying Buildroot 2026.11 package symbols and dependencies.
- Select in-kernel Wi-Fi drivers based on actual USB adapter chipset IDs, not retail model names alone.
- Package only required firmware blobs with license/provenance checks.
- Add connection management using `wpa_supplicant`, `iw` and DHCP.
- Store credentials with restrictive permissions; never include them in diagnostics or logs.
- Keep Wi-Fi support optional if it materially increases the rootfs.

### Phase 4 — Network Manager UI

Expose three modes: Files (MTP), USB Internet (NCM), and Wi-Fi USB (host). Show interface state, IP address, gateway and connection result. Provide connect/disconnect and a simple connectivity test. Avoid rescanning or blocking the launcher loop.

### Phase 5 — Validation and release

- Build rootfs and kernel separately where possible.
- Run shell syntax checks and CI.
- Review build logs and artifact contents.
- Test on a spare card only; never overwrite the original card.
- Keep the existing known-good Panel 1 graphics/audio configuration unchanged.

## Current completion status

- [x] Inspect upstream USB NCM implementation.
- [x] Confirm upstream MTP/NCM mode switching and DHCP client behavior.
- [x] Inspect experimental Buildroot defconfig; Wi-Fi userspace packages are not enabled.
- [x] Create isolated development branch.
- [x] Add read-only network diagnostic helper.
- [ ] Run diagnostic on the physical GA36-MB A33 Gecko.
- [ ] Confirm Windows NCM enumeration and internet sharing.
- [ ] Confirm USB host role and VBUS.
- [ ] Select and validate Wi-Fi adapter chipset(s).
- [ ] Add Wi-Fi packages, drivers and firmware.
- [ ] Implement/test integrated Network Manager UI.
