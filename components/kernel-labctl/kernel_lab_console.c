// SPDX-License-Identifier: MIT
/*
 * Copyright (c) 2026 Anjil Alyas
 * Author: Anjil Alyas
 *
 * Create the controlling serial terminal used by the persistent Lab 16 shell.
 *
 * Redirecting stdin, stdout and stderr to /dev/ttyS0 is not enough for a fully
 * interactive shell. This helper starts a new session, acquires ttyS0 as the
 * controlling terminal, applies basic terminal settings and then execs /bin/sh.
 */

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <unistd.h>

#define DEFAULT_CONSOLE "/dev/ttyS0"
#define DEFAULT_SHELL "/bin/sh"

/**
 * configure_terminal() - Apply the serial settings expected by the shell.
 * @fd: Open serial-terminal descriptor.
 *
 * Canonical input and echo make the socket-backed QEMU UART behave like an
 * ordinary terminal. ICRNL and ONLCR keep Enter and line endings natural when
 * the host terminal is connected through socat.
 *
 * Return: Zero on success or -1 when termios operations fail.
 */
static int configure_terminal(int fd)
{
    struct termios settings;

    if (tcgetattr(fd, &settings) == -1) {
        fprintf(stderr, "[Error] Could not read serial terminal settings [%s]\n",
                strerror(errno));
        return -1;
    }

    settings.c_iflag |= ICRNL;
    settings.c_oflag |= OPOST | ONLCR;
    settings.c_lflag |= ECHO | ICANON | ISIG;
    settings.c_cflag |= CREAD | CLOCAL;

    if (cfsetispeed(&settings, B115200) == -1 ||
        cfsetospeed(&settings, B115200) == -1 ||
        tcsetattr(fd, TCSANOW, &settings) == -1) {
        fprintf(stderr, "[Error] Could not configure serial terminal [%s]\n",
                strerror(errno));
        return -1;
    }

    return 0;
}

/**
 * attach_console() - Make the selected serial device the controlling terminal.
 * @console: Serial device path, normally /dev/ttyS0.
 *
 * setsid() makes this process a session leader without a controlling terminal.
 * The device is opened with O_NOCTTY so acquisition is explicit. TIOCSCTTY then
 * assigns the UART to the new session before dup2() connects the three standard
 * streams to it.
 *
 * Return: Zero on success or -1 on session, device, ioctl or descriptor failure.
 */
static int attach_console(const char *console)
{
    int fd;

    if (setsid() == -1) {
        fprintf(stderr, "[Error] Could not create console session [%s]\n",
                strerror(errno));
        return -1;
    }

    fd = open(console, O_RDWR | O_NOCTTY);
    if (fd == -1) {
        fprintf(stderr, "[Error] Could not open serial console [%s] [%s]\n",
                console, strerror(errno));
        return -1;
    }

    if (ioctl(fd, TIOCSCTTY, 1) == -1) {
        fprintf(stderr, "[Error] Could not acquire controlling terminal [%s] [%s]\n",
                console, strerror(errno));
        close(fd);
        return -1;
    }

    if (configure_terminal(fd) == -1) {
        close(fd);
        return -1;
    }

    if (dup2(fd, STDIN_FILENO) == -1 ||
        dup2(fd, STDOUT_FILENO) == -1 ||
        dup2(fd, STDERR_FILENO) == -1) {
        fprintf(stderr, "[Error] Could not connect shell streams to serial console [%s]\n",
                strerror(errno));
        close(fd);
        return -1;
    }

    /* dup2() has preserved the terminal on descriptors 0, 1 and 2. */
    if (fd > STDERR_FILENO) {
        close(fd);
    }

    return 0;
}

/**
 * main() - Attach a controlling serial terminal and replace this process with sh.
 * @argc: Optional console-device argument count.
 * @argv: Program name and optional console-device path.
 *
 * kernel-lab16-init supervises this helper. If the shell exits, PID 1 starts a
 * new helper so an interactive user cannot accidentally terminate init.
 *
 * Return: EXIT_FAILURE on setup or exec failure. Successful execl() does not
 * return.
 */
int main(int argc, char **argv)
{
    const char *console = DEFAULT_CONSOLE;

    if (argc > 2) {
        fprintf(stderr, "Usage: %s [console-device]\n", argv[0]);
        return EXIT_FAILURE;
    }

    if (argc == 2) {
        console = argv[1];
    }

    if (attach_console(console) == -1) {
        return EXIT_FAILURE;
    }

    /* The lab prompt makes it clear that this shell belongs to the target VM. */
    if (setenv("PS1", "kernel-lab16# ", 1) == -1 ||
        setenv("TERM", "vt100", 0) == -1) {
        fprintf(stderr, "[Error] Could not prepare interactive shell environment [%s]\n",
                strerror(errno));
        return EXIT_FAILURE;
    }

    printf("[Info] Interactive serial shell [ready] [device=%s]\n", console);
    printf("[Info] Type [poweroff -f] to stop the guest cleanly\n");
    fflush(stdout);

    execl(DEFAULT_SHELL, "sh", "-i", (char *)NULL);

    fprintf(stderr, "[Error] Could not start interactive shell [%s] [%s]\n",
            DEFAULT_SHELL, strerror(errno));
    return EXIT_FAILURE;
}
