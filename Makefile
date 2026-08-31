# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas

SHELL := /bin/bash
COMPOSE := ./scripts/compose.sh
CRASH_LAB ?= lab05
MODULE ?= kernel_lab08
PROFILE ?= lab15
SYSTEM ?= buildroot

# PROFILE is the public selector for the embedded-image families. Keep the
# user-facing Make targets shared, then map each profile to the Buildroot
# defconfig and Yocto Kas/image inputs that describe that lab's generated system.
ifeq ($(PROFILE),lab15)
BUILDROOT_DEFCONFIG ?= kernel_lab15_x86_64_defconfig
BUILDROOT_COMPONENT ?= kernel-lab15ctl
YOCTO_KAS ?= /repo/build-systems/yocto/kas/kernel-lab15.yml
YOCTO_IMAGE ?= kernel-lab15-image
else ifeq ($(PROFILE),lab16)
BUILDROOT_DEFCONFIG ?= kernel_lab16_x86_64_defconfig
BUILDROOT_COMPONENT ?= kernel-lab-driver
YOCTO_KAS ?= /repo/build-systems/yocto/kas/kernel-lab16.yml
YOCTO_IMAGE ?= kernel-lab16-image
else
$(error PROFILE [$(PROFILE)] is unsupported. Expected [lab15|lab16])
endif

# Host-visible artifacts and builder-container export paths use the same profile
# namespace so Buildroot and Yocto outputs from different labs cannot overwrite
# each other.
EMBEDDED_ARTIFACT_ROOT := artifacts/$(PROFILE)
EMBEDDED_EXPORT_ROOT := /export/$(PROFILE)

.PHONY: help preflight doctor build setup controller-up controller-down vm-start vm-stop vm-wait vm-shell vm-status vm-reset vm-reboot serial serial-log image-start image-stop image-status image-serial image-log panic collect symbols verify kdump-configure module-build module-panic driver-build driver-load driver-unload platform-build
.PHONY: buildroot-build buildroot-refresh buildroot-reset buildroot-run ccache-prepare ccache-reset ccache-zero ccache-stats ccache-print buildroot-cold buildroot-incremental buildroot-code buildroot-ccache
.PHONY: yocto-build yocto-rebuild yocto-reset yocto-run yocto-cold yocto-incremental yocto-code yocto-sstate
.PHONY: lint clean

help:
	@printf '%s\n' \
	  'Ubuntu Kernel Debug Lab' \
	  '' \
	  '  make preflight             Validate Windows/WSL2 or native-Linux host prerequisites' \
	  '  make doctor                Print concise host diagnostics for troubleshooting' \
	  '  DEBUG=1 make <target>      Show optional script/function execution tracing' \
	  '  make <target> PROFILE=lab16 Select the Lab 16 embedded image profile' \
	  '  make setup                 Build controller, download/verify Ubuntu image, create VM' \
	  '  make vm-start              Start the disposable QEMU guest' \
	  '  make vm-wait               Wait for SSH, cloud-init and pinned kernel' \
	  '  make vm-shell              Open an SSH shell in the guest' \
	  '  make serial                Attach to the interactive guest serial console' \
	  '  make serial-log            Follow the persistent serial log' \
	  '  make image-start PROFILE=lab16 SYSTEM=buildroot Start a persistent embedded QEMU guest' \
	  '  make image-serial          Attach to the persistent embedded serial console' \
	  '  make image-log PROFILE=lab16 SYSTEM=buildroot Follow the persistent embedded serial log' \
	  '  make image-status          Show the persistent embedded QEMU status' \
	  '  make image-stop            Stop the persistent embedded QEMU guest' \
	  '  make verify                Verify the provisioned lab environment' \
	  '  make panic                 Panic ONLY the disposable guest' \
	  '  make collect               Export the newest kdump and supporting crash evidence' \
	  '  make symbols               Prepare matching symbols for the selected crash lab' \
	  '  make kdump-configure       Configure crashkernel + kdump in the guest' \
	  '  make module-build          Build the panic teaching module in the guest' \
	  '  make module-panic          Panic via the panic teaching module' \
	  '  make driver-build          Build the selected misc driver module in the guest' \
	  '  make driver-load           Load the selected misc driver module in the guest' \
	  '  make driver-unload         Unload the misc driver module from the guest' \
	  '  make platform-build        Build the selected platform-driver lab modules' \
	  '  make buildroot-build       Build the configured Buildroot image' \
	  '  make buildroot-refresh     Re-copy and rebuild the configured Buildroot component' \
	  '  make buildroot-run         Boot and verify the Buildroot image' \
	  '  make buildroot-incremental Run the Buildroot unchanged-build scenario' \
	  '  make buildroot-code        Run the Buildroot component-code-change scenario' \
	  '  make buildroot-ccache      Run the Buildroot compiler-cache scenario' \
	  '  make yocto-build           Build the configured Yocto image with Kas' \
	  '  make yocto-rebuild         Rebuild Yocto with a fresh active build tree' \
	  '  make yocto-run             Boot and verify the Yocto image' \
	  '  make yocto-incremental     Run the Yocto unchanged-build scenario' \
	  '  make yocto-code            Run the Yocto component-code-change scenario' \
	  '  make yocto-sstate          Run the Yocto local-sstate scenario' \
	  '  make buildroot-cold        Run a destructive Buildroot cold-build scenario' \
	  '  make yocto-cold            Run a destructive Yocto cold-build scenario' \
	  '  make vm-reboot             Reboot the guest cleanly' \
	  '  make vm-reset              Destroy/recreate the disposable VM overlay' \
	  '  make vm-stop               Stop QEMU' \
	  '  make clean                 Stop controller and remove runtime state (keeps base image)'

preflight:
	./scripts/preflight.sh

doctor:
	./scripts/doctor.sh

build:
	$(COMPOSE) build

controller-up:
	$(COMPOSE) up -d lab-controller

controller-down:
	$(COMPOSE) down

setup: preflight build controller-up
	$(COMPOSE) exec -T lab-controller ./vm/download-image.sh
	$(COMPOSE) exec -T lab-controller ./vm/create-seed.sh
	$(COMPOSE) exec -T lab-controller ./vm/create-overlay.sh
	@echo
	@echo '[Info] Setup complete. Next command [make vm-start && make vm-wait]'

vm-start: controller-up
	$(COMPOSE) exec -T lab-controller ./vm/start.sh
	@echo '[Info] QEMU started. Next command [make vm-wait]'

vm-stop:
	-$(COMPOSE) exec -T lab-controller ./vm/stop.sh

vm-wait:
	$(COMPOSE) exec -T lab-controller ./scripts/wait-for-ssh.sh

vm-shell:
	$(COMPOSE) exec lab-controller ./scripts/guest.sh

vm-status:
	@$(COMPOSE) exec -T lab-controller bash -lc 'if [[ -f .state/qemu.pid ]] && kill -0 "$$(cat .state/qemu.pid)" 2>/dev/null; then echo "[Info] VM [running] PID [$$(cat .state/qemu.pid)]"; else echo "[Info] VM [not running]"; fi'

vm-reset: vm-stop controller-up
	$(COMPOSE) exec -T lab-controller ./vm/create-overlay.sh
	@echo '[Info] Disposable overlay [recreated]'

vm-reboot:
	$(COMPOSE) exec -T lab-controller ./scripts/guest.sh 'sudo reboot' || true

serial:
	$(COMPOSE) exec lab-controller ./scripts/serial-console.sh

serial-log:
	@echo '[Info] Following serial log [artifacts/serial.log]'
	@echo '[Info] Press [Ctrl+C] to stop'
	tail -n +1 -F artifacts/serial.log

# Persistent embedded mode is separate from buildroot-run/yocto-run. QEMU is
# daemonised and exposes ttyS0 through one shared Unix socket for image-serial.
image-start: controller-up
	$(COMPOSE) exec -T \
		-e EMBEDDED_VM_ACTION=start \
		-e BUILD_SYSTEM=$(SYSTEM) \
		-e EMBEDDED_PROFILE=$(PROFILE) \
		lab-controller ./scripts/embedded-vm.sh

image-stop:
	-$(COMPOSE) exec -T -e EMBEDDED_VM_ACTION=stop lab-controller ./scripts/embedded-vm.sh

image-status:
	$(COMPOSE) exec -T -e EMBEDDED_VM_ACTION=status lab-controller ./scripts/embedded-vm.sh

# Attach only to the already-running persistent guest. Ctrl+] disconnects this
# client while embedded-vm.sh keeps the QEMU process alive.
image-serial:
	$(COMPOSE) exec -e SERIAL_SOCKET=.state/embedded-serial.sock lab-controller ./scripts/serial-console.sh

image-log:
	@echo '[Info] Following embedded serial log [artifacts/$(PROFILE)/$(SYSTEM)/console-serial.log]'
	@echo '[Info] Press [Ctrl+C] to stop'
	tail -n +1 -F artifacts/$(PROFILE)/$(SYSTEM)/console-serial.log

panic:
	$(COMPOSE) exec -T lab-controller ./scripts/trigger-panic.sh

collect:
	$(COMPOSE) exec -T -e CRASH_LAB=$(CRASH_LAB) lab-controller ./scripts/collect-crash.sh

symbols: controller-up
	$(COMPOSE) exec -T -u root lab-controller apt-get update
	$(COMPOSE) exec -T -e CRASH_LAB=$(CRASH_LAB) lab-controller ./scripts/get-debug-symbols.sh

verify:
	$(COMPOSE) exec -T lab-controller ./scripts/verify.sh

kdump-configure:
	$(COMPOSE) exec -T lab-controller ./scripts/configure-kdump.sh

module-build:
	$(COMPOSE) exec -T lab-controller ./scripts/build-panic-module.sh

module-panic:
	$(COMPOSE) exec -T lab-controller ./scripts/load-panic-module.sh

driver-build:
	$(COMPOSE) exec -T -e MODULE=$(MODULE) lab-controller ./scripts/build-kernel-lab-module.sh

driver-load:
	$(COMPOSE) exec -T -e MODULE=$(MODULE) lab-controller ./scripts/load-kernel-lab-module.sh

driver-unload:
	$(COMPOSE) exec -T -e MODULE=$(MODULE) lab-controller ./scripts/unload-kernel-lab-module.sh

platform-build:
	$(COMPOSE) exec -T -e MODULE=$(MODULE) lab-controller ./scripts/build-platform-lab-module.sh

buildroot-build:
	mkdir -p $(EMBEDDED_ARTIFACT_ROOT)/buildroot
	$(COMPOSE) --profile embedded-build build buildroot-builder
	$(COMPOSE) --profile embedded-build run --rm \
		-e BUILDROOT_DEFCONFIG=$(BUILDROOT_DEFCONFIG) \
		-e BUILDROOT_COMPONENT_PACKAGE=$(BUILDROOT_COMPONENT) \
		-e EMBEDDED_PROFILE=$(PROFILE) \
		-e EMBEDDED_EXPORT_DIR=$(EMBEDDED_EXPORT_ROOT)/buildroot \
		buildroot-builder ./scripts/buildroot-build.sh

# The package uses SITE_METHOD=local, so Buildroot copies the project component
# files into its package work directory. Dirclean forces those files to be copied again.
buildroot-refresh:
	mkdir -p $(EMBEDDED_ARTIFACT_ROOT)/buildroot
	$(COMPOSE) --profile embedded-build build buildroot-builder
	$(COMPOSE) --profile embedded-build run --rm \
		-e BUILDROOT_DEFCONFIG=$(BUILDROOT_DEFCONFIG) \
		-e BUILDROOT_COMPONENT_PACKAGE=$(BUILDROOT_COMPONENT) \
		-e BUILDROOT_COMPONENT_REBUILD=1 \
		-e EMBEDDED_PROFILE=$(PROFILE) \
		-e EMBEDDED_EXPORT_DIR=$(EMBEDDED_EXPORT_ROOT)/buildroot \
		buildroot-builder ./scripts/buildroot-build.sh

# Cold means no Buildroot output, download cache or compiler cache. The pinned
# /work checkout is kept so the scenario measures the build rather than Git clone time.
buildroot-reset:
	$(COMPOSE) --profile embedded-build build buildroot-builder
	$(COMPOSE) --profile embedded-build run --rm -e BUILDROOT_RESET_MODE=cold buildroot-builder ./scripts/buildroot-reset.sh

buildroot-run: controller-up
	$(COMPOSE) exec -T \
		-e BUILD_SYSTEM=buildroot \
		-e EMBEDDED_PROFILE=$(PROFILE) \
		lab-controller ./scripts/embedded-run.sh

ccache-prepare:
	$(COMPOSE) --profile embedded-build run --rm -e BUILDROOT_CCACHE_ACTION=prepare buildroot-builder ./scripts/buildroot-ccache.sh

ccache-reset:
	$(COMPOSE) --profile embedded-build run --rm -e BUILDROOT_CCACHE_ACTION=reset buildroot-builder ./scripts/buildroot-ccache.sh

ccache-zero:
	$(COMPOSE) --profile embedded-build run --rm -e BUILDROOT_CCACHE_ACTION=zero-stats buildroot-builder ./scripts/buildroot-ccache.sh

ccache-stats:
	$(COMPOSE) --profile embedded-build run --rm -e BUILDROOT_CCACHE_ACTION=stats buildroot-builder ./scripts/buildroot-ccache.sh

# Scenario assertions consume ccache's stable tab-separated counters rather than
# parsing the human-readable summary printed by the target above.
ccache-print:
	$(COMPOSE) --profile embedded-build run --rm -e BUILDROOT_CCACHE_ACTION=print-stats buildroot-builder ./scripts/buildroot-ccache.sh

buildroot-cold:
	./scripts/build-scenario.sh buildroot-cold

buildroot-incremental:
	./scripts/build-scenario.sh buildroot-incremental

buildroot-code:
	./scripts/build-scenario.sh buildroot-code-change

buildroot-ccache:
	./scripts/build-scenario.sh buildroot-ccache

# Prepare new Docker volume roots before the Kas entrypoint drops privileges.
# BitBake itself remains a non-root build.
yocto-build:
	mkdir -p $(EMBEDDED_ARTIFACT_ROOT)/yocto
	$(COMPOSE) --profile embedded-build pull yocto-builder
	$(COMPOSE) --profile embedded-build run --rm --entrypoint /bin/bash yocto-builder /repo/scripts/yocto-volumes.sh
	$(COMPOSE) --profile embedded-build run --rm yocto-builder build $(YOCTO_KAS)
	# Kas shell does not forward arbitrary container environment variables.
	# Set the export context inside the shell so the selected profile survives.
	$(COMPOSE) --profile embedded-build run --rm yocto-builder shell $(YOCTO_KAS) -c \
		'YOCTO_IMAGE=$(YOCTO_IMAGE) EMBEDDED_PROFILE=$(PROFILE) EMBEDDED_EXPORT_DIR=$(EMBEDDED_EXPORT_ROOT)/yocto /repo/scripts/yocto-export.sh'

# Start with an empty BitBake build tree while keeping downloads and sstate.
# This separates shared-state restoration from normal incremental build reuse.
yocto-rebuild:
	mkdir -p $(EMBEDDED_ARTIFACT_ROOT)/yocto
	$(COMPOSE) --profile embedded-build pull yocto-builder
	$(COMPOSE) --profile embedded-build run --rm --entrypoint /bin/bash yocto-builder /repo/scripts/yocto-volumes.sh
	$(COMPOSE) --profile embedded-build run --rm --entrypoint /bin/bash yocto-builder /repo/scripts/yocto-reset.sh
	$(COMPOSE) --profile embedded-build run --rm yocto-builder build $(YOCTO_KAS)
	# Kas shell does not forward arbitrary container environment variables.
	# Set the export context inside the shell so the selected profile survives.
	$(COMPOSE) --profile embedded-build run --rm yocto-builder shell $(YOCTO_KAS) -c \
		'YOCTO_IMAGE=$(YOCTO_IMAGE) EMBEDDED_PROFILE=$(PROFILE) EMBEDDED_EXPORT_DIR=$(EMBEDDED_EXPORT_ROOT)/yocto /repo/scripts/yocto-export.sh'

# Cold means no BitBake build tree, source downloads or local sstate. The Poky
# checkout in /work is preserved so the scenario does not measure clone time.
yocto-reset:
	$(COMPOSE) --profile embedded-build pull yocto-builder
	$(COMPOSE) --profile embedded-build run --rm --entrypoint /bin/bash yocto-builder /repo/scripts/yocto-volumes.sh
	$(COMPOSE) --profile embedded-build run --rm --entrypoint /bin/bash -e YOCTO_RESET_MODE=cold yocto-builder /repo/scripts/yocto-reset.sh

yocto-run: controller-up
	$(COMPOSE) exec -T \
		-e BUILD_SYSTEM=yocto \
		-e EMBEDDED_PROFILE=$(PROFILE) \
		lab-controller ./scripts/embedded-run.sh

yocto-cold:
	./scripts/build-scenario.sh yocto-cold

yocto-incremental:
	./scripts/build-scenario.sh yocto-incremental

yocto-code:
	./scripts/build-scenario.sh yocto-code-change

yocto-sstate:
	./scripts/build-scenario.sh yocto-sstate

lint: controller-up
	$(COMPOSE) exec -T lab-controller bash -lc 'find scripts vm docker -type f -name "*.sh" -print0 | xargs -0 shellcheck'
	$(COMPOSE) config --quiet

clean: vm-stop
	$(COMPOSE) down --remove-orphans
	rm -f .state/qemu.pid .state/qemu-monitor.sock vm/cloud-init/seed.img vm/cloud-init/user-data.generated
	rm -f vm/images/overlays/kernel-lab.qcow2
	rm -f artifacts/serial.log
