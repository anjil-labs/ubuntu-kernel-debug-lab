# Lab 11: Platform device and driver binding

Lab 11 moves from the misc character-driver interface into the Linux device
model. Two separate modules represent the device-enumeration side and the
driver side so registration, matching, binding, `probe()` and `remove()` can be
observed independently.

The lab uses a synthetic platform device. Real embedded systems commonly obtain
platform devices from Device Tree, ACPI, firmware or platform setup code. The
synthetic device keeps the exercise focused on the driver model before adding
hardware resources.

## Goal

Register a platform device and a matching platform driver independently, then
observe how the platform bus binds and unbinds them.

The main concepts are:

- platform devices
- platform drivers
- device enumeration
- driver registration
- device/driver matching
- `probe()`
- `remove()`
- sysfs device and driver views
- binding and unbinding
- callback timing during registration
- device lifetime versus driver lifetime

No `/dev/kernel_lab` node is created in this lab. A platform driver does not
automatically provide a character-device interface.

## Source layout

The Lab 11 source is kept under:

```text
modules/platform_lab11/
├── Makefile
├── platform_device_lab11.c
└── platform_driver_lab11.c
```

The build produces two modules:

```text
platform_device_lab11.ko
platform_driver_lab11.ko
```

The modules have different jobs:

```text
platform_device_lab11.ko
        |
        +-- registers a synthetic platform device

platform_driver_lab11.ko
        |
        +-- registers a platform driver
        +-- supplies probe()
        +-- supplies remove()
```

Keeping them separate makes device and driver lifetime independent.

## 1. Build the modules

Start the VM if required:

```bash
make vm-start
make vm-wait
```

Build both modules:

```bash
make platform-build MODULE=platform_lab11
```

The build occurs inside the guest against the headers for the running kernel.

`modinfo` should identify:

```text
Lab 11 synthetic platform device
Lab 11 synthetic platform driver
```

The pinned `6.8.0-124-generic` kernel supports the Linux 6.8 transitional
`remove_new` platform driver callback. The v6.8 header defines it as the new
`void` callback while retaining the older `int remove` form during the API
conversion. This lab follows the API available in the pinned kernel.

## 2. Register the device without the driver

Open a guest shell:

```bash
make vm-shell
```

Then:

```bash
cd ~/lab/modules/platform_lab11
sudo insmod ./platform_device_lab11.ko
```

Confirm the module:

```bash
lsmod | grep '^platform_device_lab11'
```

Inspect the platform device:

```bash
ls -ld /sys/bus/platform/devices/kernel_lab_platform
cat /sys/bus/platform/devices/kernel_lab_platform/modalias
```

The modalias should be:

```text
platform:kernel_lab_platform
```

Check the binding state:

```bash
if test -L /sys/bus/platform/devices/kernel_lab_platform/driver; then
    readlink -f /sys/bus/platform/devices/kernel_lab_platform/driver
else
    echo '[Info] Platform device [kernel_lab_platform] is not bound'
fi
```

At this point the device exists but no matching driver has been registered.

The state is:

```text
platform bus
    |
    +-- device: kernel_lab_platform
    |
    +-- driver: none

result
    device exists
    device is unbound
    probe() has not run
```

## 3. Register the matching driver

Load:

```bash
sudo insmod ./platform_driver_lab11.ko
```

Inspect:

```bash
sudo dmesg | tail -n 20
```

The relevant ordering is:

```text
Registering platform driver
Probe matched platform device
Registered platform driver
```

`kernel_lab_driver_init()` does not call `kernel_lab_probe()` directly.

The call flow is:

```text
kernel_lab_driver_init()
        |
        v
platform_driver_register()
        |
        v
driver core searches registered devices
        |
        v
platform match succeeds
        |
        v
kernel_lab_probe()
        |
        v
platform_driver_register() returns
```

The callback can therefore run before the registration call returns to the
module init function.

## 4. Inspect the binding in sysfs

From the device side:

```bash
readlink -f \
    /sys/bus/platform/devices/kernel_lab_platform/driver
```

Expected:

```text
/sys/bus/platform/drivers/kernel_lab_platform
```

From the driver side:

```bash
ls -l /sys/bus/platform/drivers/kernel_lab_platform/
```

The directory should contain a link back to the bound device and a link to the
driver module.

Check the two independently loaded modules:

```bash
lsmod | grep -E '^platform_(device|driver)_lab11'
```

The two modules register separate objects. The platform bus holds the binding
between those objects.

## 5. Remove the driver while the device remains

Unload only the driver:

```bash
sudo rmmod platform_driver_lab11
```

Inspect:

```bash
sudo dmesg | tail -n 15
```

The driver's `remove()` callback runs while the driver is being detached.

Verify that the device survived:

```bash
test -e /sys/bus/platform/devices/kernel_lab_platform &&
    echo '[Info] Platform device still exists'

test ! -L /sys/bus/platform/devices/kernel_lab_platform/driver &&
    echo '[Info] Platform device is unbound'
```

Only the device module should remain:

```bash
lsmod | grep -E '^platform_(device|driver)_lab11'
```

This distinguishes driver removal from device removal:

```text
bound device
    |
driver unregisters
    |
    v
remove()
    |
    v
binding disappears
    |
    v
device remains
```

## 6. Rebind the existing device

Reload the driver:

```bash
sudo insmod ./platform_driver_lab11.ko
```

Then:

```bash
sudo dmesg | tail -n 10
```

The existing unbound device matches the newly registered driver and `probe()`
runs again.

Unload both modules before reversing the registration order:

```bash
sudo rmmod platform_driver_lab11
sudo rmmod platform_device_lab11
```

Verify the clean state:

```bash
test ! -e /sys/bus/platform/devices/kernel_lab_platform &&
    echo '[Info] Platform device is gone'

test ! -e /sys/bus/platform/drivers/kernel_lab_platform &&
    echo '[Info] Platform driver is gone'
```

## 7. Register the driver first

Load only the driver:

```bash
sudo insmod ./platform_driver_lab11.ko
```

The driver appears under:

```bash
ls -ld /sys/bus/platform/drivers/kernel_lab_platform
```

The device should not exist:

```bash
test ! -e /sys/bus/platform/devices/kernel_lab_platform &&
    echo '[Info] Platform device does not exist'
```

Inspect:

```bash
sudo dmesg | tail -n 10
```

Driver registration completes without `probe()` because there is no device to
match.

## 8. Make the device arrive

With the driver already registered:

```bash
sudo insmod ./platform_device_lab11.ko
```

Then:

```bash
sudo dmesg | tail -n 15
```

The relevant ordering is now:

```text
Registering platform device
Probe matched platform device
Registered platform device
```

The platform device registration caused the driver core to find the existing
driver and call its `probe()` callback before device registration returned.

Both registration orders therefore reach the same bound state:

```text
device exists + driver arrives
        |
        v
       probe

driver exists + device arrives
        |
        v
       probe
```

Binding is driven by the device model rather than module load order.

## 9. Remove the device while the driver remains

Leave the driver loaded and remove the device:

```bash
sudo rmmod platform_device_lab11
```

Inspect:

```bash
sudo dmesg | tail -n 15
```

The driver `remove()` callback runs as the device is unregistered.

Verify:

```bash
test ! -e /sys/bus/platform/devices/kernel_lab_platform &&
    echo '[Info] Platform device is gone'

test -e /sys/bus/platform/drivers/kernel_lab_platform &&
    echo '[Info] Platform driver remains registered'
```

This is the complementary unbinding case:

```text
bound device
    |
device unregisters
    |
    v
remove()
    |
    v
binding disappears
    |
    v
driver remains
```

Finish with:

```bash
sudo rmmod platform_driver_lab11
```

## 10. Device and driver lifetime

The experiments demonstrate that device lifetime, driver lifetime and binding
lifetime are separate:

```text
device lifetime
    registration ------------------------------ unregistration

driver lifetime
         registration ------------------ unregistration

binding lifetime
                  probe() ------- remove()
```

The relative registration order can change. The binding exists only while a
matching device and driver are both present.

## 11. Matching in this lab

The synthetic device is registered with the name:

```text
kernel_lab_platform
```

The platform driver uses the same driver name.

For this simple synthetic platform-device case, that provides the match that
allows the platform bus to bind them.

Real embedded platform drivers often add Device Tree or ACPI match tables.
Those mechanisms are not required to demonstrate the basic binding lifecycle
and are left out of this lab.

## 12. Why no `/dev` node appears

Labs 08 to 10 explicitly registered a misc character device, which created
`/dev/kernel_lab`.

Lab 11 registers a platform device and platform driver. That demonstrates the
kernel device model but does not itself register a user-space interface.

A real platform driver's `probe()` might go on to register a character device,
network interface, IIO device, input device or another subsystem-specific
interface. That additional layer is outside this exercise.

## 13. Known boundaries

The synthetic device has no MMIO resources, interrupts, DMA, clocks,
regulators or GPIOs.

Those omissions are intentional. Adding hardware resources at the same time as
device/driver matching would make the source of each callback less clear.

The synthetic device module represents enumeration only. It is not presented
as a normal production replacement for Device Tree, ACPI or firmware-based
enumeration.

## Challenge questions

1. What is the difference between a platform device and a platform driver?
2. Who calls `probe()`?
3. Why did `probe()` run before `platform_driver_register()` returned?
4. Why did the device exist without a driver in the first experiment?
5. What does the sysfs `driver` symlink represent?
6. Why did unloading the driver call `remove()` without deleting the device?
7. Why did reloading the driver call `probe()` again?
8. Why did loading the driver before the device not call `probe()` immediately?
9. Why did registering the device later call the existing driver's `probe()`?
10. Why did removing the device call `remove()` while leaving the driver
    registered?
11. Why does this platform driver not create a `/dev` node?
12. What would Device Tree add to a real embedded platform-driver example?

## Completion criteria

Lab 11 is complete when the following have been demonstrated:

- built both Lab 11 modules against the pinned guest kernel
- confirmed the module descriptions with `modinfo`
- registered the synthetic platform device without a driver
- confirmed the unbound device and its platform modalias in sysfs
- registered the driver and observed `probe()`
- confirmed the device-to-driver and driver-to-device sysfs relationships
- removed the driver and observed `remove()` while the device remained
- reloaded the driver and observed the existing device bind again
- registered the driver before the device and confirmed no early `probe()`
- registered the device later and observed `probe()`
- removed the device and observed `remove()` while the driver remained
- explained why binding does not depend on module load order
- explained the difference between device, driver and binding lifetime

Lab 12 continues with the dynamic fault-path module.

## References

The Lab 11 platform-device, platform-driver and binding explanations are
checked against the Linux 6.8 driver-model documentation and source.

- Linux 6.8, Platform Devices and Drivers:
  https://docs.kernel.org/6.8/driver-api/driver-model/platform.html
- Linux 6.8, Driver Binding:
  https://docs.kernel.org/6.8/driver-api/driver-model/binding.html
- Linux 6.8, Linux Kernel Device Model overview:
  https://docs.kernel.org/6.8/driver-api/driver-model/overview.html
- Linux 6.8, Device drivers infrastructure:
  https://docs.kernel.org/6.8/driver-api/infrastructure.html
- Linux v6.8, platform-device and platform-driver declarations:
  https://github.com/torvalds/linux/blob/v6.8/include/linux/platform_device.h
- Linux v6.8, platform bus implementation:
  https://github.com/torvalds/linux/blob/v6.8/drivers/base/platform.c

The Linux 6.8 binding documentation identifies device registration and driver
registration as the two events that trigger binding. It also describes the
matching and removal paths observed in the runtime experiments above.

For the version specific remove callback, the v6.8
`include/linux/platform_device.h` source is authoritative. It defines both the
legacy `int remove` callback and the transitional `void remove_new` callback,
and directs new drivers to `remove_new` during the conversion. The rendered
platform driver guide still shows the older callback form.

`platform_device_register_simple()` is used here to create a synthetic training
device. The kernel documentation notes that direct creation of platform devices
in this style is primarily associated with legacy enumeration. Production
embedded systems commonly obtain equivalent devices from Device Tree, ACPI,
firmware or platform setup code.
