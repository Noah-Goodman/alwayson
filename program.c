#include <err.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <spawn.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/file.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static const char pid_file[] = "caffeinate.pid";
static const struct sockaddr_un control = {
    .sun_family = AF_UNIX,
    .sun_path = "control.sock",
};

static pid_t wait_for(pid_t pid, int *status, int options)
{
    pid_t result;
    do
    {
        result = waitpid(pid, status, options);
    } while (result == -1 && errno == EINTR);
    return result;
}

static int lock_state_directory(void)
{
    const char *home = getenv("HOME");
    if (home == NULL || home[0] != '/')
        errx(EXIT_FAILURE, "HOME must be an absolute path");

    char path[PATH_MAX];
    int length = snprintf(path, sizeof(path), "%s/Library/Application Support/alwayson", home);
    if (length < 0 || (size_t)length >= sizeof(path))
        errx(EXIT_FAILURE, "state directory path is too long");
    if (mkdir(path, 0700) == -1 && errno != EEXIST)
        err(EXIT_FAILURE, "mkdir %s", path);

    int directory = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (directory == -1)
        err(EXIT_FAILURE, "open %s", path);

    struct stat info;
    if (fstat(directory, &info) == -1)
        err(EXIT_FAILURE, "stat %s", path);
    if (info.st_uid != geteuid() || (info.st_mode & (S_IRWXG | S_IRWXO)))
        errx(EXIT_FAILURE, "%s must be private and owned by the current user", path);
    if (fchdir(directory) == -1)
        err(EXIT_FAILURE, "enter %s", path);
    close(directory);

    int lock = open("lock", O_RDONLY | O_CREAT | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (lock == -1 || flock(lock, LOCK_EX) == -1)
        err(EXIT_FAILURE, "lock alwayson state");
    return lock;
}

static bool set_sleep_disabled(char mode)
{
    char value[] = {mode, '\0'};
    char *const args[] = {"sudo", "/usr/bin/pmset", "-a", "disablesleep", value, NULL};
    posix_spawn_file_actions_t actions;
    int error = posix_spawn_file_actions_init(&actions);
    if (error != 0)
    {
        warnx("prepare sudo: %s", strerror(error));
        return false;
    }

    pid_t pid;
    error = posix_spawn_file_actions_adddup2(&actions, STDERR_FILENO, STDOUT_FILENO);
    if (error == 0)
        error = posix_spawn(&pid, "/usr/bin/sudo", &actions, NULL, args, environ);
    posix_spawn_file_actions_destroy(&actions);
    if (error != 0)
    {
        warnx("start sudo pmset: %s", strerror(error));
        return false;
    }

    int status;
    if (wait_for(pid, &status, 0) == -1)
    {
        warn("wait for sudo pmset");
        return false;
    }
    if (WIFEXITED(status) && WEXITSTATUS(status) == 0)
        return true;
    warnx("sudo pmset -a disablesleep %c failed", mode);
    return false;
}

static int save_pid(pid_t pid)
{
    char temporary[] = "pid.XXXXXX";
    int fd = mkstemp(temporary);
    if (fd == -1)
        return errno;

    int error = dprintf(fd, "%d\n", pid) == -1 ? errno : 0;
    if (close(fd) == -1 && error == 0)
        error = errno;
    if (error == 0 && rename(temporary, pid_file) == -1)
        error = errno;
    if (error != 0)
        unlink(temporary);
    return error;
}

static int stop_child(pid_t pid)
{
    pid_t result = wait_for(pid, NULL, WNOHANG);
    if (result == pid)
        return 0;
    if (result == -1)
        return errno;

    // This parent is the only process that can reap its child. Even if the
    // child exits now, its PID stays reserved until the wait below.
    if (kill(pid, SIGTERM) == -1 && errno != ESRCH)
        return errno;
    // A stopped child needs to resume to handle the pending termination.
    if (kill(pid, SIGCONT) == -1 && errno != ESRCH)
        return errno;
    return wait_for(pid, NULL, 0) == -1 ? errno : 0;
}

static void reply(int socket_fd, int value)
{
    while (send(socket_fd, &value, sizeof(value), MSG_NOSIGNAL) == -1 && errno == EINTR)
        continue;
}

static int receive_reply(int socket_fd)
{
    int response;
    ssize_t count;
    do
    {
        count = recv(socket_fd, &response, sizeof(response), MSG_WAITALL);
    } while (count == -1 && errno == EINTR);

    if (count == sizeof(response))
        return response;
    if (count == 0 || (count == -1 && errno == ECONNRESET))
        return 0;
    return count == -1 ? -errno : -EPROTO;
}

static int send_command(char command)
{
    int fd = socket(AF_UNIX, SOCK_STREAM, 0);
    if (fd == -1)
        return -errno;

    struct timeval timeout = {.tv_sec = 5};
    int result;
    if (setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout)) == -1)
    {
        result = -errno;
    }
    else if (connect(fd, (const struct sockaddr *)&control, SUN_LEN(&control)) == -1)
    {
        result = errno == ENOENT || errno == ECONNREFUSED ? 0 : -errno;
    }
    else if (send(fd, &command, 1, MSG_NOSIGNAL) == -1)
    {
        result = errno == EPIPE || errno == ECONNRESET ? 0 : -errno;
    }
    else
    {
        result = receive_reply(fd);
    }
    close(fd);
    return result;
}

static void serve_commands(int listener, int events, pid_t child)
{
    int final_client = -1;
    for (;;)
    {
        struct kevent event;
        if (kevent(events, NULL, 0, &event, 1, NULL) == -1)
        {
            if (errno == EINTR)
                continue;
            stop_child(child);
            break;
        }
        if (event.filter == EVFILT_PROC)
        {
            wait_for(child, NULL, 0);
            break;
        }

        int client = accept(listener, NULL, NULL);
        if (client == -1)
        {
            if (errno == EINTR || errno == ECONNABORTED)
                continue;
            stop_child(child);
            break;
        }

        struct timeval timeout = {.tv_sec = 1};
        char command;
        if (setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout)) == -1 ||
            recv(client, &command, 1, 0) != 1)
        {
            close(client);
            continue;
        }

        if (command == '0')
        {
            int error = stop_child(child);
            if (error == 0)
            {
                final_client = client;
                break;
            }
            reply(client, -error);
        }
        else if (command == '1')
        {
            if (wait_for(child, NULL, WNOHANG) != 0)
            {
                final_client = client;
                break;
            }
            reply(client, child);
        }
        close(client);
    }

    // Clear the PID before giving up the socket so a new supervisor can start.
    unlink(pid_file);
    unlink(control.sun_path);
    close(listener);
    if (final_client != -1)
    {
        reply(final_client, 0);
        close(final_client);
    }
}

static int detach(void)
{
    if (setsid() == -1)
        return errno;

    int fd = open("/dev/null", O_RDWR | O_CLOEXEC);
    if (fd == -1)
        return errno;
    for (int target = STDIN_FILENO; target <= STDERR_FILENO; ++target)
    {
        if (dup2(fd, target) == -1)
        {
            int error = errno;
            close(fd);
            return error;
        }
    }
    close(fd);
    return 0;
}

static _Noreturn void supervise(int listener, int startup)
{
    int error = detach();
    if (error == 0)
    {
        // Give the child a working SIGTERM even if the caller ignored or blocked it.
        struct sigaction action = {.sa_handler = SIG_DFL};
        sigset_t signals;
        sigemptyset(&signals);
        sigaddset(&signals, SIGTERM);
        if (sigaction(SIGTERM, &action, NULL) == -1 ||
            sigprocmask(SIG_UNBLOCK, &signals, NULL) == -1)
            error = errno;
    }

    // -w also releases the assertion if the supervisor is killed directly.
    char supervisor_pid[32];
    snprintf(supervisor_pid, sizeof(supervisor_pid), "%d", getpid());
    char *const args[] = {"caffeinate", "-d", "-w", supervisor_pid, NULL};
    pid_t child = 0;
    if (error == 0)
        error = posix_spawn(&child, "/usr/bin/caffeinate", NULL, NULL, args, environ);

    int events = -1;
    if (error == 0)
    {
        events = kqueue();
        if (events == -1)
        {
            error = errno;
        }
        else
        {
            struct kevent changes[2];
            EV_SET(&changes[0], listener, EVFILT_READ, EV_ADD, 0, 0, NULL);
            EV_SET(&changes[1], child, EVFILT_PROC, EV_ADD, NOTE_EXIT, 0, NULL);
            if (kevent(events, changes, 2, NULL, 0, NULL) == -1)
                error = errno;
        }
    }
    if (error == 0)
        error = save_pid(child);
    if (error != 0 && child > 0)
        stop_child(child);

    reply(startup, error == 0 ? child : -error);
    close(startup);
    if (error == 0)
        serve_commands(listener, events, child);
    _exit(error == 0 ? EXIT_SUCCESS : EXIT_FAILURE);
}

static int start_supervisor(int lock)
{
    if (unlink(control.sun_path) == -1 && errno != ENOENT)
        return -errno;

    int listener = socket(AF_UNIX, SOCK_STREAM, 0);
    if (listener == -1)
        return -errno;
    int startup[2];
    if (fcntl(listener, F_SETFD, FD_CLOEXEC) == -1 ||
        bind(listener, (const struct sockaddr *)&control, SUN_LEN(&control)) == -1 ||
        listen(listener, 4) == -1 || socketpair(AF_UNIX, SOCK_STREAM, 0, startup) == -1)
    {
        int error = errno;
        close(listener);
        return -error;
    }

    pid_t supervisor = fork();
    if (supervisor == 0)
    {
        close(lock);
        close(startup[0]);
        if (fcntl(startup[1], F_SETFD, FD_CLOEXEC) == -1)
        {
            reply(startup[1], -errno);
            _exit(EXIT_FAILURE);
        }
        supervise(listener, startup[1]);
    }

    int result = supervisor == -1 ? -errno : 0;
    close(listener);
    close(startup[1]);
    if (supervisor > 0)
    {
        result = receive_reply(startup[0]);
        if (result <= 0)
            wait_for(supervisor, NULL, 0);
        if (result == 0)
            result = -EIO;
    }
    close(startup[0]);
    return result;
}

int main(int argc, char **argv)
{
    if (argc != 2 || (strcmp(argv[1], "0") != 0 && strcmp(argv[1], "1") != 0))
        errx(EXIT_FAILURE, "usage: alwayson 1 | alwayson 0");

    // Prevent inherited SIGCHLD settings from making children auto-reap.
    struct sigaction action = {.sa_handler = SIG_DFL};
    if (sigaction(SIGCHLD, &action, NULL) == -1)
        err(EXIT_FAILURE, "reset SIGCHLD");

    // Keep state and control descriptors out of the standard stream slots.
    for (int fd = STDIN_FILENO; fd <= STDERR_FILENO; ++fd)
    {
        if (fcntl(fd, F_GETFD) == -1 && (errno != EBADF || open("/dev/null", O_RDWR) != fd))
            err(EXIT_FAILURE, "open standard file descriptor %d", fd);
    }

    umask(077);
    int lock = lock_state_directory();
    char command = argv[1][0];
    bool power_changed = set_sleep_disabled(command);

    if (command == '1')
    {
        if (!power_changed)
            return EXIT_FAILURE;
        int pid = send_command(command);
        if (pid == 0)
            pid = start_supervisor(lock);
        if (pid < 0)
            errx(EXIT_FAILURE, "sleep disabled, but could not start or query caffeinate: %s",
                 strerror(-pid));
        if (printf("Caffeinate pid: %d\n", pid) < 0 || fflush(stdout) == EOF)
            err(EXIT_FAILURE, "print caffeinate PID");
        return EXIT_SUCCESS;
    }

    int result = send_command(command);
    if (result < 0)
        errx(EXIT_FAILURE, "stop caffeinate: %s", strerror(-result));
    if (unlink(control.sun_path) == -1 && errno != ENOENT)
        err(EXIT_FAILURE, "remove %s", control.sun_path);
    if (unlink(pid_file) == -1 && errno != ENOENT)
        err(EXIT_FAILURE, "remove %s", pid_file);
    return power_changed ? EXIT_SUCCESS : EXIT_FAILURE;
}
