# Hardware notes — GA36-MB A33 Gecko

## Memory size needs runtime confirmation

The current upstream Device Tree file `kernel/dts/ga36mb.dtsi` declares:

```dts
memory@40000000 {
    device_type = "memory";
    reg = <0x40000000 0x20000000>;
};
```

The size cell `0x20000000` is 536,870,912 bytes (512 MiB). This is the memory range exposed to Linux by this Device Tree. It is **not proof that every physical GA36-MB board contains only 512 MiB**. Some board revisions may use different DRAM packages or memory configurations, and a mismatched Device Tree can under-report installed RAM.

Do not change this to 1 GiB based on the retail box or package count alone. First compare:
- `MemTotal` in `/proc/meminfo`;
- the live Device Tree `memory/reg` value;
- the original firmware's reported usable RAM;
- DRAM chip part numbers / density and the board wiring, where available.

The new `Hardware & USB Report` Puppy menu entry collects the first two values and saves them in `/home/player/GA36-diagnostics.txt`.

## USB architecture

The current tree enables the Allwinner A33 OTG controller in `kernel/dts/ga36mb.dtsi` with `dr_mode = "otg"`, and the gadget init script exposes either:
- Serial + MTP (FunctionFS / umtprd), or
- Serial + USB NCM network (usb0).

Those modes are mutually exclusive because the controller has a limited endpoint budget. The kernel Dockerfile enables MUSB dual-role and the configfs gadget functions, and includes a MUSB gadget RX-queue patch intended to avoid losing FunctionFS OUT packets.

A failure can therefore occur at several different layers: physical cable/port/ID detection, MUSB/UDC probe, gadget bind, host enumeration, FunctionFS/umtprd, or the USB network interface and DHCP. The diagnostic report records the UDC state, selected mode, usb0 interface, service processes, relevant logs and kernel messages. No role or DT setting is changed automatically by the report.

## Safety policy for experiments

Keep the original microSD untouched. Any future Device Tree memory edit, USB role override, kernel patch, CPU frequency change or swap policy change must be tested independently on a spare card and be reversible.
