
#include <iostream>
#include <string>
#include <vector>
#include <thread>
#include <chrono>
#include <random>
#include <iomanip>
#include <atomic>
#include <mutex>
#include <algorithm>
#include <cmath>

using namespace std;
using namespace chrono;

namespace HUSS {

    constexpr int WIDTH = 65;
    atomic<bool> running{true};
    mutex consoleMutex;

    const vector<string> messages = {
        "EVERYONE IS OUT THERE PARTYING...",
        "SOMEONE IS FALLING IN LOVE...",
        "SOMEONE IS TOUCHING GRASS...",
        "AND THEN THERE IS ME...",
        "HUSS HUSS HUSS!!!"
    };

    template<typename T>
    T clampValue(T value, T low, T high) {
        return max(low, min(value, high));
    }

    void delay(int ms = 100) {
        this_thread::sleep_for(milliseconds(ms));
    }

    void printLine(char symbol = '=') {
        cout << string(WIDTH, symbol) << '\n';
    }

    void loadingBar() {
        cout << "\n[";
        for (int i = 0; i <= 40; i++) {
            cout << "\033[92m#\033[0m" << flush;
            delay(35);
        }
        cout << "] 100%\n";
    }

    void matrixEffect() {
        random_device rd;
        mt19937 gen(rd());
        uniform_int_distribution<int> dist(0, 1);

        for (int i = 0; i < 5; i++) {
            for (int j = 0; j < WIDTH; j++) {
                cout << "\033[92m" << dist(gen) << "\033[0m";
            }
            cout << '\n';
            delay(100);
        }
    }

    void showTitle() {
        cout << "\033[96m";
        printLine('=');
        cout << R"(
 _   _ _   _ ____ ____  
| | | | | | / ___/ ___| 
| |_| | | | \___ \___ \ 
|  _  | |_| |___) |___) |
|_| |_|\___/|____/____/  

       H U S S   E N G I N E
)";
        printLine('=');
        cout << "\033[0m";
    }

    void execute() {
        showTitle();

        cout << "\033[93m[ SYSTEM ] Initializing HUSS protocol...\033[0m\n";
        delay(700);

        loadingBar();

        cout << "\n\033[92m[ SYSTEM ] Neural engine activated.\033[0m\n";
        delay(700);

        matrixEffect();

        for (const auto& message : messages) {
            cout << "\n\033[96m[ TRANSMISSION ] \033[0m"
                 << message << '\n';
            delay(900);
        }

        cout << "\n\033[91m";
        printLine('*');

        const vector<string> animation = {
            "       HUSS!",
            "          HUSS!",
            "       HUSS!",
            "          HUSS!",
            "       HUSS HUSS HUSS!!!"
        };

        for (const auto& frame : animation) {
            cout << "\r" << string(WIDTH, ' ') << "\r";
            cout << frame << flush;
            delay(350);
        }

        cout << "\n\n";
        printLine('*');

        cout << "\033[96m";
        cout << "\n[ FINAL STATUS ]\n";
        cout << "Party Status  : NOT INVITED\n";
        cout << "Social Status : OFFLINE\n";
        cout << "Mental Status : HUSS HUSS HUSS\n";
        cout << "Protocol      : SUCCESSFULLY EXECUTED\n";

        printLine('=');
        cout << "\033[0m";
    }
}

int main() {
    HUSS::execute();

    return 0;
}
