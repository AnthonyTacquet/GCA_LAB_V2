#include <cstdint> 
#include <iostream>
#include <fstream>
#include <vector>
#include <time.h>
#include <chrono>
#include <time.h>

void copy(std::vector<float> &a, std::vector<float> &r, int n) {
    for (int i = 0; i < n; i++) {
        if (i < n) {
            r[i] = a[i];
        }
    }
}

void transpose(std::vector<float> &a, std::vector<float> &r, int n, int N) {
    for (int i = 0; i < n; i++) {
        if (i < n) {
            int row = i / N;
            int col = i % N;
            if (i < n) {
                r[i] = a[col*N+row];
            }
        }
    }
}

void write_to_csv(std::ofstream &csv_file, int bytes, float ms) {
    csv_file << bytes << "," << ms << "\n";
}

int main (void) {
    int N = 2;

    std::ofstream csv_file("data_ses4_1_2_cpu.csv");
    csv_file << "bytes,ms\n";

    // #############################################################

    int p = 1;
    int p_max = 9;

    int COUNT = 20;
    
    for ( ; p <= p_max; p++) {
        N = pow(2, p);
        float total_ms = 0;

        // Create matrix
        std::vector<float> matrix;
        srand((unsigned)time(NULL));

        for (int i = 0; i < N * N; i++){
            float randomValue = static_cast<float>(std::rand()) / RAND_MAX * 100; // Generates between 0 and 100
            randomValue = std::round(randomValue * 100.0f) / 100.0f;
            matrix.push_back(randomValue);
        }

        // Allocate output
        std::vector<float> r(N * N);


        // take an average
        for (int i = 0; i < COUNT; i++) {
            // Start Timing
            const auto start = std::chrono::steady_clock::now();

            // Run the Device code
            // copy(matrix, r, N * N);
            transpose(matrix, r, N * N, N);

            // Stop timing
            const auto end = std::chrono::steady_clock::now();
            std::chrono::duration<double> elapsed{end - start};
            float ms = (float)(elapsed.count() * 1000.0);

            total_ms += ms;
        }
        
        float avg_ms = total_ms / COUNT;

        float bytes_transferred = N * N * 4;
        double bw = (bytes_transferred / (avg_ms * pow(10,6)));

        write_to_csv(csv_file, bytes_transferred, avg_ms);
        std::cout << "Avg duration for size: " << N << " and equals a bandwidth of " << bw << "GB/s and took " << avg_ms << " ms" << std::endl;
    }

    // #############################################################

    csv_file.close();

    
    return 0;
}