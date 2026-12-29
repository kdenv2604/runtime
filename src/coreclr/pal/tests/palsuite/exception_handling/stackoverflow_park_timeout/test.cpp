// Licensed to the .NET Foundation under one or more agreements.
// The .NET Foundation licenses this file to you under the MIT license.

#if defined(__FreeBSD__) && defined(_DEBUG) && (defined(__i386__) || defined(__x86_64__))
#define TEST_STACK_OVERFLOW_PARK
#include <cerrno>
#include <chrono>
#include <cstdlib>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <string>
#include <sys/resource.h>
#include <sys/wait.h>
#include <thread>
#include <unistd.h>
#endif

#include <palsuite.h>

#ifdef TEST_STACK_OVERFLOW_PARK
extern "C" [[noreturn]] void PAL_TestStackOverflowPark();

namespace
{
using namespace std::chrono;

constexpr char TimeoutMessage[] = "Stack overflow handler did not complete in time; terminating.\n";

struct Pipe
{
    int Read = -1;
    int Write = -1;

    bool Open()
    {
        int ends[2];
        if (pipe(ends) != 0)
            return false;
        Read = ends[0];
        Write = ends[1];
        return true;
    }

    static void Close(int& end)
    {
        if (end < 0)
            return;
        close(end);
        end = -1;
    }

    ~Pipe()
    {
        Close(Read);
        Close(Write);
    }
};

bool FillPipe(int end)
{
    int flags = fcntl(end, F_GETFL);
    if (flags < 0 || fcntl(end, F_SETFL, flags | O_NONBLOCK) != 0)
        return false;

    // Fill the pipe to its last available byte and restore blocking mode.
    char bytes[256] = {};
    for (size_t size : {sizeof(bytes), size_t{1}})
    {
        while (write(end, bytes, size) >= 0 || errno == EINTR)
        {
        }
        if (errno != EAGAIN)
            return false;
    }
    return fcntl(end, F_SETFL, flags) == 0;
}

void ReadOutput(int end, std::string& output)
{
    char buffer[256];
    while (output.size() < 4096)
    {
        ssize_t len = read(end, buffer, sizeof(buffer));
        if (len > 0)
            output.append(buffer, static_cast<size_t>(len));
        else if (len == 0 || errno != EINTR)
            return;
    }
}

bool RunCase(int argc, char* argv[], const char* setting, seconds limit, bool expectAbort, bool blockStderr = false)
{
    Pipe error;
    Pipe ready;
    if (!error.Open() || !ready.Open())
        return false;

    int flags = fcntl(error.Read, F_GETFL);
    if (flags < 0 || fcntl(error.Read, F_SETFL, flags | O_NONBLOCK) != 0 ||
        (blockStderr && !FillPipe(error.Write)))
        return false;

    // Initialize PAL only in the child so termination does not affect the runner.
    pid_t child = fork();
    if (child < 0)
        return false;
    if (child == 0)
    {
        Pipe::Close(error.Read);
        Pipe::Close(ready.Read);
        rlimit coreLimit = {0, 0};
        if (setrlimit(RLIMIT_CORE, &coreLimit) != 0 ||
            setenv("DOTNET_StackOverflowParkTimeout", setting, 1) != 0 ||
            unsetenv("COMPlus_StackOverflowParkTimeout") != 0 || PAL_Initialize(argc, argv) != 0 ||
            dup2(error.Write, STDERR_FILENO) < 0)
            _exit(2);
        if (error.Write != STDERR_FILENO)
            Pipe::Close(error.Write);

        // Check that the termination path resets the disposition and unblocks the signal.
        struct sigaction ignored = {};
        ignored.sa_handler = SIG_IGN;
        sigset_t mask;
        if (sigemptyset(&ignored.sa_mask) != 0 || sigaction(SIGABRT, &ignored, nullptr) != 0 ||
            sigemptyset(&mask) != 0 || sigaddset(&mask, SIGABRT) != 0 ||
            pthread_sigmask(SIG_BLOCK, &mask, nullptr) != 0 ||
            write(ready.Write, "R", 1) != 1)
            _exit(3);
        Pipe::Close(ready.Write);
        PAL_TestStackOverflowPark();
    }

    if (!blockStderr)
        Pipe::Close(error.Write);
    Pipe::Close(ready.Write);
    pollfd readiness = {ready.Read, POLLIN, 0};
    char marker = '\0';
    bool entered = poll(&readiness, 1, 5000) > 0 && read(ready.Read, &marker, 1) == 1 && marker == 'R';
    int status = 0;
    pid_t waited = 0;
    std::string output;
    if (entered)
    {
        auto deadline = steady_clock::now() + limit;
        while (true)
        {
            if (!blockStderr)
                ReadOutput(error.Read, output);
            do
            {
                waited = waitpid(child, &status, WNOHANG);
            } while (waited < 0 && errno == EINTR);
            if (waited != 0 || steady_clock::now() >= deadline)
                break;
            std::this_thread::sleep_for(milliseconds(10));
        }
    }

    bool alive = entered && waited == 0;
    if (waited == 0)
    {
        // Terminate and reap only the child created by this test case.
        kill(child, SIGKILL);
        while (waitpid(child, &status, 0) < 0 && errno == EINTR)
        {
        }
    }
    if (!blockStderr)
        ReadOutput(error.Read, output);

    bool signaled = waited == child && WIFSIGNALED(status) && WTERMSIG(status) == SIGABRT;
    if (!entered || (expectAbort ? !signaled : !alive))
        return false;
    if (blockStderr)
    {
        // The parent still shares the writer's open file description.
        int writerFlags = fcntl(error.Write, F_GETFL);
        return writerFlags >= 0 && (writerFlags & O_NONBLOCK) == 0;
    }

    size_t take = output.find(" take\n");
    size_t park = output.find(" park\n");
    size_t timeout = output.find(TimeoutMessage);
    if (take == std::string::npos || park == std::string::npos || take >= park ||
        output.find("SO tid=") >= take || output.find("SO tid=", take) >= park)
        return false;
    if (!expectAbort)
        return timeout == std::string::npos;
    return timeout != std::string::npos && park < timeout &&
        output.find(TimeoutMessage, timeout + sizeof(TimeoutMessage) - 1) == std::string::npos;
}
}
#endif

PALTEST(exception_handling_stackoverflow_park_timeout, "exception_handling/stackoverflow_park_timeout/paltest_stackoverflow_park_timeout")
{
#ifdef TEST_STACK_OVERFLOW_PARK
    if (!RunCase(argc, argv, "3", seconds(6), true))
    {
        Trace("Stack overflow parking timeout did not terminate the child with SIGABRT and the expected diagnostics.\n");
        return FAIL;
    }
    if (!RunCase(argc, argv, "0", seconds(20), false))
    {
        Trace("Explicit zero did not preserve stack overflow parking during the observation window.\n");
        return FAIL;
    }
    if (!RunCase(argc, argv, "3invalid", seconds(6), false))
    {
        Trace("Malformed stack overflow timeout was interpreted as a three-second timeout.\n");
        return FAIL;
    }
    if (!RunCase(argc, argv, "3", seconds(6), true, true))
    {
        Trace("A full blocking stderr pipe prevented stack overflow parking from terminating the child.\n");
        return FAIL;
    }
#else
    Trace("Stack overflow parking hook requires a FreeBSD x86-family Debug or Checked build.\n");
#endif
    return PASS;
}
