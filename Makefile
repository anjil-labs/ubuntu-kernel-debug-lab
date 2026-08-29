# SPDX-License-Identifier: MIT
#
# Copyright (c) 2026 Anjil Alyas
# Author: Anjil Alyas

SHELL := /bin/bash
COMPOSE := ./scripts/compose.sh
CRASH_LAB ?= lab05
MODULE ?= kernel_lab08

.PHONY: help preflight doctor build setup controller-up controller-down vm-start vm-stop vm-wait vm-shell vm-status vm-reset vm-reboot serial serial-log panic collect symbols verify kdump-configure module-build module-panic driver-build driver-load driver-unload platform-build lint clean

help:
	@printf '%s\n' \
	  'Ubuntu Kernel Debug Lab' \
	  '' \
	  '  make preflight         Validate Windows/WSL2 or native-Linux host prerequisites' \
	  '  make doctor            Print concise host diagnostics for troubleshooting' \
	  '  DEBUG=1 make <target> Show optional script/function execution tracing' \
	  '  make setup             Build controller, download/verify Ubuntu image, create VM' \
	  '  make vm-start          Start the disposable QEMU guest' \
	  '  make vm-wait           Wait for SSH, cloud-init and pinned kernel' \
	  '  make vm-shell          Open an SSH shell in the guest' \
	  '  make serial            Attach to the interactive guest serial console' \
	  '  make serial-log        Follow the persistent serial log' \
	  '  make verify            Verify the provisioned lab environment' \
	  '  make panic             Panic ONLY the disposable guest' \
	  '  make collect           Export the newest kdump and supporting crash evidence' \
	  '  make symbols           Prepare matching symbols for the selected crash lab' \
	  '  make kdump-configure   Configure crashkernel + kdump in the guest' \
	  '  make module-build      Build the panic teaching module in the guest' \
	  '  make module-panic      Panic via the panic teaching module' \
	  '  make driver-build      Build the selected misc driver module in the guest' \
	  '  make driver-load       Load the selected misc driver module in the guest' \
	  '  make driver-unload     Unload the misc driver module from the guest' \
	  '  make platform-build    Build the selected platform-driver lab modules' \
	  '  make vm-reboot         Reboot the guest cleanly' \
	  '  make vm-reset          Destroy/recreate the disposable VM overlay' \
	  '  make vm-stop           Stop QEMU' \
	  '  make clean             Stop controller and remove runtime state (keeps base image)'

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

lint: controller-up
	$(COMPOSE) exec -T lab-controller bash -lc 'find scripts vm -type f -name "*.sh" -print0 | xargs -0 shellcheck'
	$(COMPOSE) config --quiet

clean: vm-stop
	$(COMPOSE) down --remove-orphans
	rm -f .state/qemu.pid .state/qemu-monitor.sock vm/cloud-init/seed.img vm/cloud-init/user-data.generated
	rm -f vm/images/overlays/kernel-lab.qcow2
	rm -f artifacts/serial.log
