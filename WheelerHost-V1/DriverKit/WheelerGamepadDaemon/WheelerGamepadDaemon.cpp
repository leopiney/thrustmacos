//
//  WheelerGamepadDaemon.cpp
//  Wheeler Virtual Gamepad Daemon
//
//  Raw passthrough: receives 9-byte HID reports over UDP and forwards to the dext.
//  All mapping logic lives in the Swift app.
//

#include <iostream>
#include <thread>
#include <chrono>
#include <atomic>
#include <signal.h>
#include <unistd.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <syslog.h>
#include <IOKit/IOKitLib.h>
#include <CoreFoundation/CoreFoundation.h>

// Wheeler Gamepad Driver constants
#define kWheelerGamepadDriverClassName "WheelerGamepadService"
#define kWheelerGamepadUserClientMethodSetState 0

#define DAEMON_VERSION "2.0.0-passthrough"

// HID report size (must match WheelerHIDReport in the dext)
static constexpr int HID_REPORT_SIZE = 9;

class WheelerGamepadDaemon {
private:
    std::atomic<bool> m_running{false};
    io_service_t m_service{0};
    io_connect_t m_connection{0};
    int m_udpSocket{-1};
    struct sockaddr_in m_serverAddr{};

    static constexpr int UDP_PORT = 12000;

public:
    WheelerGamepadDaemon() = default;
    ~WheelerGamepadDaemon() { cleanup(); }

    bool initialize() {
        openlog("WheelerGamepadDaemon", LOG_PID | LOG_CONS, LOG_DAEMON);
        syslog(LOG_INFO, "Wheeler Gamepad Daemon starting (raw passthrough mode)...");

        if (!connectToDriver()) {
            syslog(LOG_ERR, "Failed to connect to Wheeler gamepad driver");
            return false;
        }

        if (!setupUDPServer()) {
            syslog(LOG_ERR, "Failed to setup UDP server");
            return false;
        }

        syslog(LOG_INFO, "Wheeler Gamepad Daemon initialized successfully");
        return true;
    }

    void run() {
        m_running = true;
        syslog(LOG_INFO, "Wheeler Gamepad Daemon running on UDP port %d (expecting %d-byte reports)", UDP_PORT, HID_REPORT_SIZE);

        while (m_running) {
            processUDPMessages();
            std::this_thread::sleep_for(std::chrono::milliseconds(1));
        }

        syslog(LOG_INFO, "Wheeler Gamepad Daemon stopped");
    }

    void stop() {
        m_running = false;
    }

private:
    bool connectToDriver() {
        CFMutableDictionaryRef matchingDict = IOServiceNameMatching(kWheelerGamepadDriverClassName);
        if (matchingDict) {
            m_service = IOServiceGetMatchingService(kIOMainPortDefault, matchingDict);
        }

        if (m_service != 0) {
            io_name_t name;
            IORegistryEntryGetName(m_service, name);
            fprintf(stderr, "Found service: %s (id=0x%x)\n", name, m_service);
        } else {
            fprintf(stderr, "Wheeler gamepad service not found. Is the dext loaded?\n");
            syslog(LOG_ERR, "Wheeler gamepad driver not found. Is the DriverKit extension loaded?");
            return false;
        }

        kern_return_t ret = IOServiceOpen(m_service, mach_task_self(), 0, &m_connection);
        if (ret != KERN_SUCCESS) {
            fprintf(stderr, "IOServiceOpen failed: 0x%x\n", ret);
            syslog(LOG_ERR, "Failed to open connection to driver: 0x%x", ret);
            IOObjectRelease(m_service);
            m_service = 0;
            return false;
        }

        fprintf(stderr, "Connected to Wheeler gamepad driver successfully! (daemon %s, report=%d bytes)\n", DAEMON_VERSION, HID_REPORT_SIZE);
        syslog(LOG_INFO, "Connected to Wheeler gamepad driver");
        return true;
    }

    bool setupUDPServer() {
        m_udpSocket = socket(AF_INET, SOCK_DGRAM, 0);
        if (m_udpSocket < 0) {
            syslog(LOG_ERR, "Failed to create UDP socket");
            return false;
        }

        int opt = 1;
        if (setsockopt(m_udpSocket, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt)) < 0) {
            syslog(LOG_WARNING, "Failed to set SO_REUSEADDR");
        }

        memset(&m_serverAddr, 0, sizeof(m_serverAddr));
        m_serverAddr.sin_family = AF_INET;
        m_serverAddr.sin_addr.s_addr = INADDR_ANY;
        m_serverAddr.sin_port = htons(UDP_PORT);

        if (bind(m_udpSocket, (struct sockaddr*)&m_serverAddr, sizeof(m_serverAddr)) < 0) {
            syslog(LOG_ERR, "Failed to bind UDP socket to port %d", UDP_PORT);
            close(m_udpSocket);
            m_udpSocket = -1;
            return false;
        }

        syslog(LOG_INFO, "UDP server listening on port %d", UDP_PORT);
        return true;
    }

    void processUDPMessages() {
        uint8_t report[HID_REPORT_SIZE];
        struct sockaddr_in clientAddr;
        socklen_t clientLen = sizeof(clientAddr);

        fd_set readfds;
        FD_ZERO(&readfds);
        FD_SET(m_udpSocket, &readfds);

        struct timeval timeout;
        timeout.tv_sec = 0;
        timeout.tv_usec = 1000; // 1ms timeout

        int result = select(m_udpSocket + 1, &readfds, nullptr, nullptr, &timeout);
        if (result <= 0) {
            return;
        }

        ssize_t bytesReceived = recvfrom(m_udpSocket, report, sizeof(report), 0,
                                        (struct sockaddr*)&clientAddr, &clientLen);

        if (bytesReceived == HID_REPORT_SIZE) {
            static int pktCount = 0;
            if (++pktCount <= 3 || pktCount % 500 == 0)
                fprintf(stderr, "[pkt %d] %02x %02x %02x %02x %02x %02x btn=%02x%02x hat=%02x\n",
                    pktCount, report[0], report[1], report[2], report[3], report[4], report[5],
                    report[7], report[6], report[8]);
            sendToDriver(report, HID_REPORT_SIZE);
        }
    }

    void sendToDriver(const uint8_t *report, size_t size) {
        if (m_connection == 0) {
            return;
        }

        size_t outputSize = 0;
        kern_return_t ret = IOConnectCallStructMethod(
            m_connection,
            kWheelerGamepadUserClientMethodSetState,
            report,
            size,
            nullptr,
            &outputSize
        );

        static int callCount = 0;
        callCount++;
        if (ret == KERN_SUCCESS) {
            static int okCount = 0;
            if (++okCount <= 3 || okCount % 500 == 0)
                fprintf(stderr, "[send ok %d/%d]\n", okCount, callCount);
        } else {
            static int errorCount = 0;
            if (++errorCount <= 10 || errorCount % 100 == 0)
                fprintf(stderr, "[send FAIL %d/%d] ret=0x%x\n", errorCount, callCount, ret);
        }
    }

    void cleanup() {
        if (m_udpSocket >= 0) {
            close(m_udpSocket);
            m_udpSocket = -1;
        }

        if (m_connection != 0) {
            IOServiceClose(m_connection);
            m_connection = 0;
        }

        if (m_service != 0) {
            IOObjectRelease(m_service);
            m_service = 0;
        }

        closelog();
    }
};

// Global daemon instance for signal handling
WheelerGamepadDaemon* g_daemon = nullptr;

void signalHandler(int signal) {
    syslog(LOG_INFO, "Received signal %d, shutting down...", signal);
    if (g_daemon) {
        g_daemon->stop();
    }
}

int main(int argc, char* argv[]) {
    bool daemonMode = false;
    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "-d") == 0 || strcmp(argv[i], "--daemon") == 0) {
            daemonMode = true;
            break;
        }
    }

    if (daemonMode) {
        pid_t pid = fork();
        if (pid < 0) {
            std::cerr << "Fork failed" << std::endl;
            return 1;
        }
        if (pid > 0) {
            return 0;
        }

        setsid();
        chdir("/");
        close(STDIN_FILENO);
        close(STDOUT_FILENO);
        close(STDERR_FILENO);
    }

    signal(SIGINT, signalHandler);
    signal(SIGTERM, signalHandler);
    signal(SIGHUP, signalHandler);

    WheelerGamepadDaemon daemon;
    g_daemon = &daemon;

    if (!daemon.initialize()) {
        std::cerr << "Failed to initialize Wheeler Gamepad Daemon" << std::endl;
        return 1;
    }

    daemon.run();

    return 0;
}
