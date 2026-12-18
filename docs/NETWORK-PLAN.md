# GA36 Network and USB Connectivity Plan

Status: implementation in progress — USB protocol and Wi-Fi driver matrix expanded  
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
- The feature branch Buildroot defconfig includes `wpa_supplicant`, `wpa_cli`, `iw`, wireless-regdb and chipset-specific firmware. The Wi-Fi password is provided by a user-created configuration file on the HOME partition, copied at runtime to a rootfs file with mode 0600.

## Kernel and Device Tree review (Panel 1 recovery branch)

The Panel 1 kernel artifact used by the tested recovery package was built successfully in Actions run `49883971740` (artifact `ga36mb-a33-panel1-kernel-linux-7.3.8`, SHA-256 `9b4351c867beb08d66d319507f7f6dea758a1c20c3ad0402c2093167523ff518`). Its manifest pins Linux v7.3.8 and source commit `b893e00fed26028929fa9f7c6bf73aea886d7507`. The package workflow verifies this manifest before assembling the recovery ZIP.

The separate Panel 1 kernel build branch was inspected:

- Its Dockerfile pins stable Linux **v7.3.8** and starts from `sunxi_defconfig`.
- It explicitly enables `CONFIG_USB_MUSB_HDRC`, `CONFIG_USB_MUSB_SUNXI`, `CONFIG_USB_MUSB_DUAL_ROLE`, `CONFIG_PHY_SUN4I_USB`, EHCI/OHCI host controllers, and USB ConfigFS gadget support.
- It explicitly enables the ConfigFS ACM, FunctionFS and NCM functions, which are the kernel pieces required by the existing serial + MTP/NCM gadget design.
- The A33 device tree includes the common GA36-MB DTSI, where `&usb_otg` is `dr_mode = "otg"`, the USB PHY uses the PH8 ID-detect GPIO and the USB power-supply node, and EHCI/OHCI are enabled.
- The A23 DTSI contains additional AXP223/VBUS details. Those A23-specific changes must not be copied into the user's A33 Gecko device tree without evidence.
- Important source-tree mismatch: the release branch's checked-in `kernel/Dockerfile` still says Linux v7.2.9, while the approved recovery package downloads the separately built v7.3.8 artifact from run `49883971740`. The new feature branch must use the v7.3.8 kernel build source/workflow when creating any replacement kernel; it must not silently rebuild the older v7.2.9 Dockerfile.
- The Linux 7.3.8 target enables the in-tree MT7601U, RTL8XXXU (including RTL8188EU-family devices), RT2800USB and ATH9K_HTC drivers. These symbols must survive final `olddefconfig` and compile before an artifact is released. `MT76x2U` was requested repeatedly but is removed by `olddefconfig` despite its documented prerequisites appearing enabled; it is excluded from this release, so MT7612U dongles are not supported.
- RTL8188EU support uses the in-tree `CONFIG_RTL8XXXU` driver in Linux v7.3.8, not the retired legacy `CONFIG_R8188EU` symbol. The rootfs includes the matching `rtlwifi/rtl8188eufw.bin` firmware. Physical adapter compatibility still needs testing by USB ID.

This is evidence that the current Panel 1 kernel build intends to support dual-role USB and NCM gadget mode. It is not proof that the GA36-MB A33 Gecko board's OTG port enumerates correctly in host or device mode.

## Hardware risk / blocker

A separate GA36-MB A33 Rhododendron report describes the OTG port not being enumerated by Windows. Another GA36-MB V1.2 report describes broader OTG host/device failures on an A23 variant. These reports do not prove that this user's A33 Gecko board has the same fault, but they show that enabling software packages alone is insufficient.

The user now confirms that the OTG port works on the physical console. This materially reduces hardware uncertainty. We still need to test each role and gadget protocol on the actual A33 Gecko Panel 1 before changing PHY/VBUS/Device Tree settings; no forced role or GPIO changes are planned.

## Intended operating modes

The OTG port is a single dual-role port, so the initial design uses mutually exclusive modes:

- **Files (MTP):** USB device/gadget mode, FunctionFS MTP.
- **Internet by USB cable:** USB device/gadget mode with selectable CDC NCM, CDC ECM or RNDIS. NCM is the initial default; RNDIS is available for Windows compatibility; ECM is available for Linux hosts. Only one network function is bound at a time. The PC-to-console internet-sharing path uses a DHCP client on `usb0`.
- **Wi-Fi USB adapter:** USB host mode; the OTG port powers/enumerates a supported Wi-Fi adapter. System Settings now has a dedicated Wi-Fi USB (Host) choice. A `wpa_supplicant.conf` file on HOME supplies the SSID/password; the boot helper launches `wpa_supplicant` and DHCP automatically.

Do not promise simultaneous Wi-Fi-host and USB-gadget operation on the same physical OTG port. Do not remove serial console support without a tested fallback.

## Implementation phases

### Phase 0 — Read-only diagnosis (started)

- Collect SoC, board and Device Tree identity.
- Inspect UDC state, USB enumeration, role/VBUS indicators and kernel messages.
- Inspect existing gadget mode and logs.
- Inspect network interfaces, routes, kernel modules, firmware and available network utilities.
- Do not collect Wi-Fi scan results, SSIDs, passwords or saved credentials.
- Do not modify the running system.

Diagnostic helpers: `GA36_NETWORK_DIAGNOSE.sh` (full read-only report) and `ga36-wifi-detect.sh` (USB IDs, bound drivers and wireless interfaces; no Wi-Fi scan).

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
- Package only required firmware blobs with license/provenance checks. MT7601U, Realtek RTL8XXXU (`rtlwifi/rtl8188eufw.bin`), Ralink RT2XX and Atheros AR9271 firmware are selected. MT76x2U/MT7612U firmware is excluded with its driver until the Kconfig issue is resolved.
- Add connection management using `wpa_supplicant`, `iw` and DHCP.
- Store credentials with restrictive permissions; never include them in diagnostics or logs.
- Keep Wi-Fi support optional if it materially increases the rootfs.

### Phase 4 — Network Manager UI

Current Settings UI exposes three choices: Files (MTP), USB Internet (NCM), and Wi-Fi USB (Host). ECM and RNDIS remain available through `usb-mode.sh` for compatibility troubleshooting. Wi-Fi credentials are configured by editing `HOME/wifi/wpa_supplicant.conf` on a PC; the system starts `wpa_supplicant` and DHCP when Host mode is selected. A graphical SSID/password manager and live connection status remain future work.

### Phase 5 — Validation and release

- Build rootfs and kernel separately where possible.
- Run shell syntax checks and CI.
- Review build logs and artifact contents.
- Test on a spare card only; never overwrite the original card.
- Keep the existing known-good Panel 1 graphics/audio configuration unchanged.

## Current completion status

- [x] Inspect upstream USB NCM implementation.
- [x] Confirm upstream MTP/NCM mode switching and DHCP client behavior.
- [x] Inspect experimental Buildroot defconfig and enable the Wi-Fi client userspace stack.
- [x] Create isolated development branch.
- [x] Add read-only network diagnostic helper.
- [ ] Run diagnostic on the physical GA36-MB A33 Gecko.
- [ ] Confirm Windows NCM enumeration and internet sharing.
- [ ] Test RNDIS on Windows 10 and ECM on Linux; keep each as a selectable, mutually exclusive gadget mode.
- [ ] Confirm USB host role and VBUS with a physical USB Wi-Fi adapter.
- [ ] Select and validate Wi-Fi adapter chipset(s).
- [ ] Investigate why MT76x2U disappears from the Linux 7.3.8 Kconfig and add it only after a dedicated build validates it.
- [ ] Physically test supported USB Wi-Fi chipset families, including RTL8188EU variants using the in-tree rtl8xxxu driver.
- [x] Add Wi-Fi packages, drivers, firmware, and a HOME-based WPA configuration template.
- [x] Add Wi-Fi USB host-mode selection and automatic wpa_supplicant/DHCP startup.
- [ ] Implement a graphical SSID/password manager; the current method uses a configuration file on HOME.
