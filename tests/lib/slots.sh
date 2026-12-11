# Shared by tests/*/run.sh: limits how many test games run at once across every runner on the machine
# (parallel runs, other terminals, helper agents), and runs them at low CPU and I/O priority so the desktop
# stays responsive.
#   RV_TEST_SLOTS     maximum concurrent test games (default 2)
#   RV_TEST_NICE      nice level for the game (default 19; set 0 to disable)
# Usage: . tests/lib/slots.sh; rv_acquire_slot; <launch with $RV_LOWPRIO prefix>; ...; rv_release_slot

RV_SLOT_DIR="${XDG_RUNTIME_DIR:-/tmp}/rv-test-slots"
RV_LOWPRIO=""
if [ "${RV_TEST_NICE:-19}" != "0" ]; then
	RV_LOWPRIO="nice -n ${RV_TEST_NICE:-19}"
	command -v ionice > /dev/null 2>&1 && RV_LOWPRIO="${RV_LOWPRIO} ionice -c3"
fi

# Takes one of the RV_TEST_SLOTS lock files (fd 9), waiting until one is free.
rv_acquire_slot() {
	mkdir -p "${RV_SLOT_DIR}"
	waited=0
	while :; do
		i=1
		while [ "${i}" -le "${RV_TEST_SLOTS:-2}" ]; do
			exec 9> "${RV_SLOT_DIR}/slot.${i}"
			if flock -n 9; then
				[ "${waited}" -gt 0 ] && echo "     (waited ${waited}s for a free test slot)"
				return 0
			fi
			exec 9>&-
			i=$((i + 1))
		done
		sleep 5
		waited=$((waited + 5))
	done
}

rv_release_slot() {
	exec 9>&-
}
