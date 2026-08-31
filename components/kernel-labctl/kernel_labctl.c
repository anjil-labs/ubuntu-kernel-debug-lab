// SPDX-License-Identifier: MIT
/*
 * Copyright (c) 2026 Anjil Alyas
 * Author: Anjil Alyas
 *
 * Project-owned userspace control and verification client for /dev/kernel_lab.
 *
 * This is not a standard Linux utility. Lab 16 runs it after kernel_lab.ko has
 * been loaded. It identifies the generated image, writes a known message to the
 * misc driver, reopens the device at file offset zero and verifies that the
 * same bytes can be read back.
 */

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/utsname.h>
#include <unistd.h>

/* Written into the root filesystem by the Buildroot or Yocto package. */
#define BUILD_SYSTEM_FILE "/etc/kernel-lab-build-system"
#define BUILD_SYSTEM_SIZE 64
#define DEVICE_PATH "/dev/kernel_lab"
#define READ_BUFFER_SIZE 128

/* Keep one fixed payload so a failed round trip is easy to recognise in logs. */
#define TEST_MESSAGE "kernel_lab: userspace round trip\n"

/**
 * read_build_system() - Read the image build-system marker.
 * @buffer: Destination buffer.
 * @buffer_size: Size of the destination buffer.
 *
 * Buildroot and Yocto install the same executable. The marker lets runtime
 * evidence state which image construction path produced the running rootfs.
 *
 * Return: Zero on success or -1 when the marker cannot be read.
 */
static int read_build_system(char *buffer, size_t buffer_size)
{
	FILE *file;
	size_t length;

	file = fopen(BUILD_SYSTEM_FILE, "r");
	if (!file)
		return -1;

	if (!fgets(buffer, buffer_size, file)) {
		fclose(file);
		return -1;
	}

	fclose(file);

	/* Remove the line ending so the marker can be printed inside log brackets. */
	length = strlen(buffer);
	while (length > 0 &&
	       (buffer[length - 1] == '\n' || buffer[length - 1] == '\r')) {
		buffer[length - 1] = '\0';
		length--;
	}

	return 0;
}

/**
 * write_test_message() - Write the known Lab 16 message to the driver.
 *
 * A fresh open file starts at offset zero. The driver's write handler stores
 * the payload and advances that descriptor's file position by the bytes
 * written.
 *
 * Return: Zero on success or -1 on open, write or close failure.
 */
static int write_test_message(void)
{
	const size_t message_length = strlen(TEST_MESSAGE);
	ssize_t bytes_written;
	int fd;

	fd = open(DEVICE_PATH, O_WRONLY);
	if (fd < 0) {
		fprintf(stderr,
			"[Error] Failed to open device for writing [%s] [%s]\n",
			DEVICE_PATH,
			strerror(errno));
		return -1;
	}

	bytes_written = write(fd, TEST_MESSAGE, message_length);
	if (bytes_written != (ssize_t)message_length) {
		fprintf(stderr,
			"[Error] Driver write was incomplete [expected=%zu] [actual=%zd]\n",
			message_length,
			bytes_written);
		close(fd);
		return -1;
	}

	if (close(fd) != 0) {
		fprintf(stderr, "[Error] Failed to close write descriptor [%s]\n",
			strerror(errno));
		return -1;
	}

	return 0;
}

/**
 * verify_test_message() - Read the driver buffer and compare the known message.
 *
 * The device is deliberately reopened instead of reusing the write descriptor.
 * Reopening creates a new file instance at offset zero. Reading on the original
 * descriptor would start after the data just written and could return EOF.
 *
 * Return: Zero when the round trip matches or -1 on failure.
 */
static int verify_test_message(void)
{
	char buffer[READ_BUFFER_SIZE];
	const size_t message_length = strlen(TEST_MESSAGE);
	ssize_t bytes_read;
	int fd;

	fd = open(DEVICE_PATH, O_RDONLY);
	if (fd < 0) {
		fprintf(stderr,
			"[Error] Failed to open device for reading [%s] [%s]\n",
			DEVICE_PATH,
			strerror(errno));
		return -1;
	}

	bytes_read = read(fd, buffer, sizeof(buffer));
	if (bytes_read < 0) {
		fprintf(stderr, "[Error] Driver read failed [%s]\n",
			strerror(errno));
		close(fd);
		return -1;
	}

	if (close(fd) != 0) {
		fprintf(stderr, "[Error] Failed to close read descriptor [%s]\n",
			strerror(errno));
		return -1;
	}

	if (bytes_read != (ssize_t)message_length ||
	    memcmp(buffer, TEST_MESSAGE, message_length) != 0) {
		fprintf(stderr,
			"[Error] Driver round trip did not match [expected_bytes=%zu] [actual_bytes=%zd]\n",
			message_length,
			bytes_read);
		return -1;
	}

	printf("[Info] Driver round trip [passed] [bytes=%zd]\n", bytes_read);

	return 0;
}

/**
 * main() - Verify the image identity and userspace-to-driver data path.
 *
 * The init script is responsible for loading kernel_lab.ko before this program
 * runs. Keeping module lifecycle outside this executable makes its purpose
 * narrow: prove that the device node can carry data between userspace and the
 * driver.
 *
 * Return: Zero when every runtime check passes, otherwise one.
 */
int main(void)
{
	struct utsname system_info;
	char build_system[BUILD_SYSTEM_SIZE];

	if (read_build_system(build_system, sizeof(build_system)) != 0) {
		fprintf(stderr,
			"[Error] Build system marker [%s] could not be read\n",
			BUILD_SYSTEM_FILE);
		return 1;
	}

	if (uname(&system_info) != 0) {
		fprintf(stderr, "[Error] uname() failed [%s]\n", strerror(errno));
		return 1;
	}

	printf("[Info] Lab 16 userspace verification [ready]\n");
	printf("[Info] Build system [%s]\n", build_system);
	printf("[Info] Kernel release [%s]\n", system_info.release);
	printf("[Info] Device [%s]\n", DEVICE_PATH);

	if (write_test_message() != 0)
		return 1;

	if (verify_test_message() != 0)
		return 1;

	return 0;
}
