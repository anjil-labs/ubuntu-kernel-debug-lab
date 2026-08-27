// SPDX-License-Identifier: GPL-2.0-only
/*
 * Copyright (c) 2026 Anjil Alyas
 * Author: Anjil Alyas
 *
 * Panic the disposable training VM.
 */

#include <linux/init.h>
#include <linux/kernel.h>
#include <linux/module.h>

/**
 * @brief Load the teaching module and panic the guest.
 *
 * Using panic() directly in the first module exercise keeps the call path easy
 * to find in the serial log and kdump output. Later labs can use less direct
 * faults once this basic path is familiar.
 *
 * @return Does not return. panic() stops the running kernel.
 *
 * @warning Loading this module crashes the disposable lab VM.
 */
static int __init panic_lab_init(void)
{
	pr_debug("[Debug] [>> Entering panic_lab.%s()]\n", __func__);
	pr_info("[Info] Triggering training panic\n");

	/* No exit log here because panic() does not return. */
	panic("panic_lab: training panic");
}

/**
 * @brief Unload the teaching module if its init path did not panic.
 *
 * This should not run in the normal exercise because panic_lab_init() calls
 * panic(). Keep the exit function so the module still has the normal
 * kernel module layout.
 */
static void __exit panic_lab_exit(void)
{
	pr_debug("[Debug] [>> Entering panic_lab.%s()]\n", __func__);
	pr_info("[Info] panic_lab unloaded\n");
	pr_debug("[Debug] [<< Exiting panic_lab.%s()]\n", __func__);
}

module_init(panic_lab_init);
module_exit(panic_lab_exit);

MODULE_LICENSE("GPL");
MODULE_AUTHOR("Anjil Alyas");
MODULE_DESCRIPTION("Panic module for an isolated kernel-debugging lab");
