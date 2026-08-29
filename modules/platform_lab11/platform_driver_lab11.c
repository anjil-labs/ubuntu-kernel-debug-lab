// SPDX-License-Identifier: GPL-2.0-only
/*
 * Copyright (c) 2026 Anjil Alyas
 * Author: Anjil Alyas
 */

#include <linux/init.h>
#include <linux/module.h>
#include <linux/platform_device.h>

#define KERNEL_LAB_PLATFORM_NAME "kernel_lab_platform"
#define KERNEL_LAB_ID "platform_driver_lab11"

/**
 * kernel_lab_probe() - Handle a matching platform device.
 * @pdev: Platform device matched to this driver.
 *
 * Return: Zero on success.
 */
static int kernel_lab_probe(struct platform_device *pdev)
{
	pr_debug("[Debug] [>> Entering %s()]\n", __func__);

	pr_info(
		"[Info] Probe matched platform device [%s] "
		"[driver=%s] [module=%s]\n",
		dev_name(&pdev->dev),
		KERNEL_LAB_PLATFORM_NAME,
		KERNEL_LAB_ID);

	pr_debug("[Debug] [<< Exiting %s()] [rc=0]\n", __func__);

	return 0;
}

/**
 * kernel_lab_remove() - Handle removal of a bound platform device.
 * @pdev: Platform device being detached from this driver.
 */
static void kernel_lab_remove(struct platform_device *pdev)
{
	pr_debug("[Debug] [>> Entering %s()]\n", __func__);

	pr_info(
		"[Info] Remove callback for platform device [%s] "
		"[driver=%s] [module=%s]\n",
		dev_name(&pdev->dev),
		KERNEL_LAB_PLATFORM_NAME,
		KERNEL_LAB_ID);

	pr_debug("[Debug] [<< Exiting %s()] [rc=0]\n", __func__);
}

static struct platform_driver kernel_lab_platform_driver = {
	.probe = kernel_lab_probe,
	/* Linux 6.8 uses remove_new for the void remove callback transition. */
	.remove_new = kernel_lab_remove,
	.driver = {
		.name = KERNEL_LAB_PLATFORM_NAME,
	},
};

/**
 * kernel_lab_driver_init() - Register the platform driver.
 *
 * Return: Zero on success or a negative errno.
 */
static int __init kernel_lab_driver_init(void)
{
	int rc;

	pr_debug("[Debug] [>> Entering %s()]\n", __func__);

	pr_info(
		"[Info] Registering platform driver [%s] [module=%s]\n",
		KERNEL_LAB_PLATFORM_NAME,
		KERNEL_LAB_ID);

	rc = platform_driver_register(&kernel_lab_platform_driver);
	if (rc) {
		pr_err(
			"[Error] Failed to register platform driver [%s] [rc=%d]\n",
			KERNEL_LAB_PLATFORM_NAME,
			rc);
		pr_debug("[Debug] [<< Exiting %s()] [rc=%d]\n",
			 __func__, rc);

		return rc;
	}

	pr_info(
		"[Info] Registered platform driver [%s] [module=%s]\n",
		KERNEL_LAB_PLATFORM_NAME,
		KERNEL_LAB_ID);

	pr_debug("[Debug] [<< Exiting %s()] [rc=0]\n", __func__);

	return 0;
}

/**
 * kernel_lab_driver_exit() - Unregister the platform driver.
 */
static void __exit kernel_lab_driver_exit(void)
{
	pr_debug("[Debug] [>> Entering %s()]\n", __func__);

	pr_info(
		"[Info] Unregistering platform driver [%s] [module=%s]\n",
		KERNEL_LAB_PLATFORM_NAME,
		KERNEL_LAB_ID);

	platform_driver_unregister(&kernel_lab_platform_driver);

	pr_info(
		"[Info] Unregistered platform driver [%s] [module=%s]\n",
		KERNEL_LAB_PLATFORM_NAME,
		KERNEL_LAB_ID);

	pr_debug("[Debug] [<< Exiting %s()] [rc=0]\n", __func__);
}

module_init(kernel_lab_driver_init);
module_exit(kernel_lab_driver_exit);

MODULE_LICENSE("GPL v2");
MODULE_AUTHOR("Anjil Alyas");
MODULE_DESCRIPTION("Lab 11 synthetic platform driver");

