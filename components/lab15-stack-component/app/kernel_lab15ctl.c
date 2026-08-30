// SPDX-License-Identifier: MIT
/*
 * Copyright (c) 2026 Anjil Alyas
 * Author: Anjil Alyas
 *
 * Report basic runtime identity from the Lab 15 target image.
 */

#include <stdio.h>
#include <string.h>
#include <sys/utsname.h>

#define BUILD_SYSTEM_FILE "/etc/kernel-lab15-build-system"
#define BUILD_SYSTEM_SIZE 64
#define COMPONENT_VERSION "1.0"

/**
 * @brief Read the build system marker from the target image.
 *
 * @param buffer Destination buffer.
 * @param buffer_size Size of the destination buffer.
 *
 * @return 0 on success.
 * @return -1 if the marker cannot be opened or read.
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

	/* The marker is one line. Remove its line ending before printing it. */
	length = strlen(buffer);
	while (length > 0 &&
	       (buffer[length - 1] == '\n' || buffer[length - 1] == '\r')) {
		buffer[length - 1] = '\0';
		length--;
	}

	return 0;
}

/**
 * @brief Print the runtime identity used by the integration check.
 *
 * @return 0 when the runtime identity is available.
 * @return 1 if required runtime identity data cannot be read.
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
		fprintf(stderr, "[Error] uname() failed\n");
		return 1;
	}

	printf("[Info] Lab 15 component [ready] [version=%s]\n",
	       COMPONENT_VERSION);
	printf("[Info] Build system [%s]\n", build_system);
	printf("[Info] Kernel release [%s]\n", system_info.release);
	printf("[Info] Machine [%s]\n", system_info.machine);

	return 0;
}
