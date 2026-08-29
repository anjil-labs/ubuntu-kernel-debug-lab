// SPDX-License-Identifier: GPL-2.0-only
/*
 * Copyright (c) 2026 Anjil Alyas
 * Author: Anjil Alyas
 */

#include <linux/err.h>
#include <linux/init.h>
#include <linux/module.h>
#include <linux/platform_device.h>

#define KERNEL_LAB_PLATFORM_NAME "kernel_lab_platform"
#define KERNEL_LAB_ID "platform_device_lab11"

static struct platform_device *kernel_lab_platform_device;

/**
 * kernel_lab_device_init() - Register the synthetic platform device.
 *
 * The synthetic device represents the enumeration side of the platform
 * driver model. A real embedded system would normally obtain equivalent
 * device information from firmware, Device Tree, ACPI or platform setup
 * code.
 *
 * Return: Zero on success or a negative errno.
 */
static int __init kernel_lab_device_init(void)
{
	int rc;

	pr_debug("[Debug] [>> Entering %s()]\n", __func__);

	pr_info(
		"[Info] Registering platform device [%s] [module=%s]\n",
		KERNEL_LAB_PLATFORM_NAME,
		KERNEL_LAB_ID);

	kernel_lab_platform_device = platform_device_register_simple(
		KERNEL_LAB_PLATFORM_NAME,
		PLATFORM_DEVID_NONE,
		NULL,
		0);

	if (IS_ERR(kernel_lab_platform_device)) {
		rc = PTR_ERR(kernel_lab_platform_device);
		kernel_lab_platform_device = NULL;

		pr_err(
			"[Error] Failed to register platform device [%s] [rc=%d]\n",
			KERNEL_LAB_PLATFORM_NAME,
			rc);
		pr_debug("[Debug] [<< Exiting %s()] [rc=%d]\n",
			 __func__, rc);

		return rc;
	}

	pr_info(
		"[Info] Registered platform device [%s] [module=%s]\n",
		dev_name(&kernel_lab_platform_device->dev),
		KERNEL_LAB_ID);

	pr_debug("[Debug] [<< Exiting %s()] [rc=0]\n", __func__);

	return 0;
}

/**
 * kernel_lab_device_exit() - Unregister the synthetic platform device.
 */
static void __exit kernel_lab_device_exit(void)
{
	pr_debug("[Debug] [>> Entering %s()]\n", __func__);

	pr_info(
		"[Info] Unregistering platform device [%s] [module=%s]\n",
		KERNEL_LAB_PLATFORM_NAME,
		KERNEL_LAB_ID);

	platform_device_unregister(kernel_lab_platform_device);

	pr_info(
		"[Info] Unregistered platform device [%s] [module=%s]\n",
		KERNEL_LAB_PLATFORM_NAME,
		KERNEL_LAB_ID);

	pr_debug("[Debug] [<< Exiting %s()] [rc=0]\n", __func__);
}

module_init(kernel_lab_device_init);
module_exit(kernel_lab_device_exit);

MODULE_LICENSE("GPL v2");
MODULE_AUTHOR("Anjil Alyas");
MODULE_DESCRIPTION("Lab 11 synthetic platform device");

