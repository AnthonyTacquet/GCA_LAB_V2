
#include <cstdint>      // Data types
#include <iostream>     // File operations
#include <fstream>
#include <vector>
#include <time.h>

__global__ void transpose(float *a, float *r, int n, int N) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    int strides = n / (blockDim.x * gridDim.x);

    for (int i = 0; i < strides; i++) {
        int array_index = idx + (i * blockDim.x);

        int row = array_index / N;
        int col = array_index % N;
        if (array_index < n) {
            r[array_index] = a[col*N+row];
        }
    }
}

void write_to_csv(std::ofstream &csv_file, int bytes, float ms) {
    csv_file << bytes << "," << ms << "\n";
}

int main (void) {
    float *d_a, *d_r;
    int N = 2;

    std::ofstream csv_file("data_ses4_1_2.csv");
    csv_file << "bytes,ms\n";


    // #############################################################

    int MAX_BLOCKS = 5;
    int BLOCKS = 10;

    int p = 1;
    int p_max = 9;

    int THREADS = 1024;
    int COUNT = 20;
    
    // Run function once before timing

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
        std::vector<float> res(N * N);

        // Allocate Device memory
        cudaMalloc((void**)&d_a, N * N * sizeof(float));
        cudaMalloc((void**)&d_r, N * N * sizeof(float));

        cudaMemcpy(d_a, matrix.data(), N * N * sizeof(float), cudaMemcpyHostToDevice);

        // take an average
        for (int i = 0; i < COUNT; i++) {
            // Start Timing
            cudaEvent_t start_cuda, stop_cuda;
            cudaEventCreate(&start_cuda);
            cudaEventCreate(&stop_cuda);
            cudaEventRecord(start_cuda);

            // Run the Device code
            transpose<<<BLOCKS, THREADS>>>(d_a, d_r, N * N, N);

            // Stop timing
            cudaEventRecord(stop_cuda);
            cudaEventSynchronize(stop_cuda);
            float ms;
            cudaEventElapsedTime(&ms, start_cuda, stop_cuda);

            total_ms += ms;
        }
        
        float avg_ms = total_ms / COUNT;
        int strides = (N*N) / (BLOCKS * THREADS);

        float bytes_transferred = N * N * 4;
        double bw = (bytes_transferred / (avg_ms * pow(10,6)));

        write_to_csv(csv_file, bytes_transferred, avg_ms);
        std::cout << "Avg duration for " << BLOCKS << " blocks, " << THREADS << " size: " << N << " and equals a bandwidth of " << bw << "GB/s and took " << avg_ms << " ms" << std::endl;
    }

    // #############################################################

    cudaFree(d_a);
    cudaFree(d_r);
    
    return 0;
}