// SPDX-License-Identifier: GPL-2.0-only
/*
 * Copyright (c) 2026 Anjil Alyas
 * Author: Anjil Alyas
 *
 * Minimal misc character driver for the kernel debugging lab.
 */

#include <linux/fs.h>
#include <linux/init.h>
#include <linux/kernel.h>
#include <linux/miscdevice.h>
#include <linux/module.h>
#include <linux/uaccess.h>

#define KERNEL_LAB_ID "kernel_lab10"
#define KERNEL_LAB_BUFFER_SIZE 128

static char kernel_lab_buffer[KERNEL_LAB_BUFFER_SIZE] =
	"kernel_lab: hello from kernel space\n";

static size_t kernel_lab_buffer_length =
	sizeof("kernel_lab: hello from kernel space\n") - 1;

/**
 * kernel_lab_write() - Copy user supplied data into the driver buffer.
 * @file: Open file instance.
 * @buffer: User space source buffer.
 * @count: Number of bytes supplied by the caller.
 * @offset: Current file position.
 *
 * A write starting at offset zero replaces the previous contents. Further
 * writes through the same open file continue from the current offset.
 *
 * Return: Number of bytes stored or a negative errno.
 */
static ssize_t kernel_lab_write(
	struct file *file,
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
		pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=%d]\n",
			 __func__, -EINVAL);
		return -EINVAL;
	}

	if (*offset >= KERNEL_LAB_BUFFER_SIZE) {
		pr_warn("[Warning] Driver buffer is full [size=%d]\n",
			KERNEL_LAB_BUFFER_SIZE);
		pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=%d]\n",
			 __func__, -ENOSPC);
		return -ENOSPC;
	}

	write_offset = *offset;
	space_remaining =
		KERNEL_LAB_BUFFER_SIZE - (size_t)write_offset;
	bytes_to_copy = min(count, space_remaining);

	if (copy_from_user(
		    kernel_lab_buffer + (size_t)write_offset,
		    buffer,
		    bytes_to_copy)) {
		pr_err("[Error] Failed to copy user data into driver buffer\n");
		pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=%d]\n",
			 __func__, -EFAULT);
		return -EFAULT;
	}

	*offset += bytes_to_copy;

	if (write_offset == 0)
		kernel_lab_buffer_length = bytes_to_copy;
	else if ((size_t)*offset > kernel_lab_buffer_length)
		kernel_lab_buffer_length = (size_t)*offset;

	pr_info("[Info] Wrote [%zu] bytes to [/dev/kernel_lab]\n",
		bytes_to_copy);

	pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=%zu]\n",
		 __func__, bytes_to_copy);

	return bytes_to_copy;
}

/**
 * kernel_lab_read() - Copy driver data to user space.
 * @file: Open file instance of /dev/kernel_lab.
 * @buffer: User space destination buffer.
 * @count: Maximum number of bytes requested.
 * @offset: Current file position.
 *
 * Return: Number of bytes copied, zero at end of file, or a negative errno.
 */
static ssize_t kernel_lab_read(
	struct file *file,
	char __user *buffer,
	size_t count,
	loff_t *offset)
{
	size_t message_length;
	size_t bytes_remaining;
	size_t bytes_to_copy;

	pr_debug("[Debug] [>> Entering kernel_lab.%s()]\n", __func__);

	message_length = kernel_lab_buffer_length;

	if (*offset >= message_length) {
		pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=0]\n",
			 __func__);
		return 0;
	}

	bytes_remaining = message_length - *offset;
	bytes_to_copy = min(count, bytes_remaining);

	if (copy_to_user(
		    buffer,
		    kernel_lab_buffer + *offset,
		    bytes_to_copy)) {
		pr_err("[Error] Failed to copy driver data to user space\n");
		pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=%d]\n",
			 __func__, -EFAULT);
		return -EFAULT;
	}

	*offset += bytes_to_copy;

	pr_info("[Info] Read [%zu] bytes from [/dev/kernel_lab]\n",
		bytes_to_copy);

	pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=%zu]\n",
		 __func__, bytes_to_copy);

	return bytes_to_copy;
}

/**
 * @brief Handle a user space open of /dev/kernel_lab.
 *
 * This version of the driver traces open and release. Read and write callbacks
 * are left unsupported so the missing-operation behaviour can be observed.
 *
 * @param inode VFS inode associated with the device node.
 * @param file Open file instance created by the VFS.
 *
 * @return 0 on success.
 */
static int kernel_lab_open(struct inode *inode, struct file *file)
{
	pr_debug("[Debug] [>> Entering kernel_lab.%s()]\n", __func__);
	pr_info("[Info] Device [/dev/kernel_lab] opened\n");
	pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=0]\n", __func__);

	return 0;
}

/**
 * @brief Handle the final close of an open /dev/kernel_lab file.
 *
 * @param inode VFS inode associated with the device node.
 * @param file Open file instance being released.
 *
 * @return 0 on success.
 */
static int kernel_lab_release(struct inode *inode, struct file *file)
{
	pr_debug("[Debug] [>> Entering kernel_lab.%s()]\n", __func__);
	pr_info("[Info] Device [/dev/kernel_lab] released\n");
	pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=0]\n", __func__);

	return 0;
}

/*
 * The VFS reaches driver callbacks through this table of function pointers.
 * Only open and release are implemented in this Lab 08 version.
 */
static const struct file_operations kernel_lab_fops = {
	.owner = THIS_MODULE,
	.open = kernel_lab_open,
	.read = kernel_lab_read,
	.write = kernel_lab_write,
	.release = kernel_lab_release,
};

/*
 * MISC_DYNAMIC_MINOR lets the misc subsystem allocate the minor number. The
 * device name is used for the /dev node created by devtmpfs or udev.
 */
static struct miscdevice kernel_lab_device = {
	.minor = MISC_DYNAMIC_MINOR,
	.name = "kernel_lab",
	.fops = &kernel_lab_fops,
};

/**
 * @brief Register the misc character device.
 *
 * @return 0 on success or the error returned by misc_register().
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

	pr_info("[Info] Registered misc device [/dev/%s] [minor=%d] [module=%s]\n",
		kernel_lab_device.name, kernel_lab_device.minor, KERNEL_LAB_ID);
	pr_debug("[Debug] [<< Exiting kernel_lab.%s()] [rc=0]\n", __func__);

	return 0;
}

/**
 * @brief Deregister the misc character device.
 */
static void __exit kernel_lab_exit(void)
{
	pr_debug("[Debug] [>> Entering kernel_lab.%s()]\n", __func__);

	misc_deregister(&kernel_lab_device);
	pr_info("[Info] Deregistered misc device [/dev/%s] [module=%s]\n",
		kernel_lab_device.name, KERNEL_LAB_ID);

	pr_debug("[Debug] [<< Exiting kernel_lab.%s()]\n", __func__);
}

module_init(kernel_lab_init);
module_exit(kernel_lab_exit);

MODULE_LICENSE("GPL");
MODULE_AUTHOR("Anjil Alyas");
MODULE_DESCRIPTION("Lab 10 misc character driver read and write");
