// SPDX-License-Identifier: GPL-2.0-only
/*
 * Copyright (c) 2026 Anjil Alyas
 * Author: Anjil Alyas
 *
 * Reusable misc character driver for the embedded Linux integration labs.
 *
 * The module registers /dev/kernel_lab through the misc-device framework and
 * keeps a small in-kernel buffer. Lab 16 loads it from the generated rootfs and
 * uses kernel_labctl to prove a userspace write/read round trip. The driver is
 * intentionally loadable here so module packaging and lifecycle remain visible.
 */

#include <linux/fs.h>
#include <linux/init.h>
#include <linux/kernel.h>
#include <linux/miscdevice.h>
#include <linux/module.h>
#include <linux/uaccess.h>

#define KERNEL_LAB_BUFFER_SIZE 128
#define KERNEL_LAB_DEVICE_NAME "kernel_lab"
#define KERNEL_LAB_VERSION "1.0"

/*
 * One shared buffer is enough for the single-client Lab 16 verification path.
 * Later concurrency exercises can introduce locking when there is a real need.
 */
static char kernel_lab_buffer[KERNEL_LAB_BUFFER_SIZE] =
	"kernel_lab: module ready\n";
static size_t kernel_lab_buffer_length =
	sizeof("kernel_lab: module ready\n") - 1;

/**
 * kernel_lab_write() - Copy user supplied data into the driver buffer.
 * @file: Open file instance.
 * @buffer: User space source buffer.
 * @count: Number of bytes supplied by the caller.
 * @offset: Current file position.
 *
 * A write starting at offset zero replaces the previous contents. The runtime
 * verification uses one writer at a time, so locking is outside this
 * component's current correctness boundary.
 *
 * Return: Number of bytes stored or a negative errno.
 */
static ssize_t kernel_lab_write(struct file *file,
				const char __user *buffer,
				size_t count,
				loff_t *offset)
{
	loff_t write_offset;
	size_t space_remaining;
	size_t bytes_to_copy;

	pr_debug("[Debug] [>> Entering kernel_lab.%s()]\n", __func__);

	if (count == 0) {
		pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=0]\n",
			 __func__);
		return 0;
	}

	if (*offset < 0) {
		pr_err("[Error] Invalid write offset [%lld]\n",
		       (long long)*offset);
		return -EINVAL;
	}

	if (*offset >= KERNEL_LAB_BUFFER_SIZE) {
		pr_warn("[Warning] Driver buffer is full [size=%d]\n",
			KERNEL_LAB_BUFFER_SIZE);
		return -ENOSPC;
	}

	write_offset = *offset;
	space_remaining = KERNEL_LAB_BUFFER_SIZE - (size_t)write_offset;
	bytes_to_copy = min(count, space_remaining);

	if (copy_from_user(kernel_lab_buffer + (size_t)write_offset,
			   buffer,
			   bytes_to_copy)) {
		pr_err("[Error] Failed to copy user data into driver buffer\n");
		return -EFAULT;
	}

	*offset += bytes_to_copy;

	if (write_offset == 0)
		kernel_lab_buffer_length = bytes_to_copy;
	else if ((size_t)*offset > kernel_lab_buffer_length)
		kernel_lab_buffer_length = (size_t)*offset;

	pr_info("[Info] Wrote [%zu] bytes to [/dev/%s]\n",
		bytes_to_copy, KERNEL_LAB_DEVICE_NAME);
	pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=%zu]\n",
		 __func__, bytes_to_copy);

	return bytes_to_copy;
}

/**
 * kernel_lab_read() - Copy driver data to user space.
 * @file: Open file instance.
 * @buffer: User space destination buffer.
 * @count: Maximum number of bytes requested.
 * @offset: Current file position.
 *
 * Return: Number of bytes copied, zero at end of file, or a negative errno.
 */
static ssize_t kernel_lab_read(struct file *file,
			       char __user *buffer,
			       size_t count,
			       loff_t *offset)
{
	size_t bytes_remaining;
	size_t bytes_to_copy;

	pr_debug("[Debug] [>> Entering kernel_lab.%s()]\n", __func__);

	if (*offset >= kernel_lab_buffer_length) {
		pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=0]\n",
			 __func__);
		return 0;
	}

	bytes_remaining = kernel_lab_buffer_length - (size_t)*offset;
	bytes_to_copy = min(count, bytes_remaining);

	if (copy_to_user(buffer,
			 kernel_lab_buffer + (size_t)*offset,
			 bytes_to_copy)) {
		pr_err("[Error] Failed to copy driver data to user space\n");
		return -EFAULT;
	}

	*offset += bytes_to_copy;

	pr_info("[Info] Read [%zu] bytes from [/dev/%s]\n",
		bytes_to_copy, KERNEL_LAB_DEVICE_NAME);
	pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=%zu]\n",
		 __func__, bytes_to_copy);

	return bytes_to_copy;
}

/**
 * kernel_lab_open() - Trace a user space open of /dev/kernel_lab.
 * @inode: VFS inode associated with the device node.
 * @file: Open file instance created by the VFS.
 *
 * Return: Zero on success.
 */
static int kernel_lab_open(struct inode *inode, struct file *file)
{
	pr_debug("[Debug] [>> Entering kernel_lab.%s()]\n", __func__);
	pr_info("[Info] Device [/dev/%s] opened\n", KERNEL_LAB_DEVICE_NAME);
	pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=0]\n", __func__);

	return 0;
}

/**
 * kernel_lab_release() - Trace the final close of /dev/kernel_lab.
 * @inode: VFS inode associated with the device node.
 * @file: Open file instance being released.
 *
 * Return: Zero on success.
 */
static int kernel_lab_release(struct inode *inode, struct file *file)
{
	pr_debug("[Debug] [>> Entering kernel_lab.%s()]\n", __func__);
	pr_info("[Info] Device [/dev/%s] released\n", KERNEL_LAB_DEVICE_NAME);
	pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=0]\n", __func__);

	return 0;
}

/*
 * The VFS dispatch table is the userspace-to-driver boundary for this module.
 * Reads and writes on /dev/kernel_lab arrive at the callbacks below.
 */
static const struct file_operations kernel_lab_fops = {
	.owner = THIS_MODULE,
	.open = kernel_lab_open,
	.read = kernel_lab_read,
	.write = kernel_lab_write,
	.release = kernel_lab_release,
};

/* MISC_DYNAMIC_MINOR avoids assigning a fixed minor number for the lab. */
static struct miscdevice kernel_lab_device = {
	.minor = MISC_DYNAMIC_MINOR,
	.name = KERNEL_LAB_DEVICE_NAME,
	.fops = &kernel_lab_fops,
};

/**
 * kernel_lab_init() - Register the misc character device.
 *
 * Return: Zero on success or the error returned by misc_register().
 */
static int __init kernel_lab_init(void)
{
	int rc;

	pr_debug("[Debug] [>> Entering kernel_lab.%s()]\n", __func__);

	rc = misc_register(&kernel_lab_device);
	if (rc) {
		pr_err("[Error] Failed to register misc device [rc=%d]\n", rc);
		return rc;
	}

	pr_info("[Info] Registered misc device [/dev/%s] [minor=%d] [version=%s]\n",
		kernel_lab_device.name,
		kernel_lab_device.minor,
		KERNEL_LAB_VERSION);
	pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=0]\n", __func__);

	return 0;
}

/**
 * kernel_lab_exit() - Deregister the misc character device.
 */
static void __exit kernel_lab_exit(void)
{
	pr_debug("[Debug] [>> Entering kernel_lab.%s()]\n", __func__);

	misc_deregister(&kernel_lab_device);
	pr_info("[Info] Deregistered misc device [/dev/%s]\n",
		KERNEL_LAB_DEVICE_NAME);

	pr_debug("[Debug] [<< Exiting kernel_lab.%s()]\n", __func__);
}

module_init(kernel_lab_init);
module_exit(kernel_lab_exit);

MODULE_LICENSE("GPL v2");
MODULE_AUTHOR("Anjil Alyas");
MODULE_DESCRIPTION("Reusable misc character driver for the kernel debugging lab");
MODULE_VERSION(KERNEL_LAB_VERSION);
