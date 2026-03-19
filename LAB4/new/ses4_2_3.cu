
#include <cstdint>      // Data types
#include <iostream>     // File operations
#include <fstream>
#include <vector>
#include <time.h>

#define N 2

__constant__ int a[N * N];
__constant__ int b[N * N];

__global__ void multiply(int *r, int n) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;

    int row_r = idx / N;
    int col_r = idx % N;

    if (idx < n) {
        for(int i = 0; i < N; i++){
           r[idx] += a[row_r * N + i] * b[i * N + col_r];
        }
    }
}

void write_to_csv(std::ofstream &csv_file, int n_times_n, float ms) {
    csv_file << n_times_n << "," << ms << "\n";
}

int main (void) {
    float *d_a, *d_b, *d_r;

    std::ofstream csv_file("data_ses4_2_3.csv", std::ios::app);
    csv_file << "n_times_n,ms\n";

    // #############################################################

    int MAX_BLOCKS = 5;
    int BLOCKS = 10;

    int p = 1;
    int p_max = 9;

    int THREADS = 1024;
    int COUNT = 20;

    float total_ms = 0;

    // Create matrix
    std::vector<float> matrixa;
    std::vector<float> matrixb;
    srand((unsigned)time(NULL));

    for (int i = 0; i < N * N; i++){
        float randomValue = static_cast<float>(std::rand()) / RAND_MAX * 100; // Generates between 0 and 100
        randomValue = std::round(randomValue * 100.0f) / 100.0f;
        matrixa.push_back(randomValue);
        matrixb.push_back(randomValue);
    }

    // Allocate output
    std::vector<float> res(N * N);

    // Allocate Device memory
    cudaMalloc((void**)&d_r, N * N * sizeof(float));

    cudaMemcpyToSymbol(a, matrixa.data(), N * M * sizeof(int));
    cudaMemcpyToSymbol(b, matrixb.data(), N * M * sizeof(int));

    // take an average
    for (int i = 0; i < COUNT; i++) {
        // Start Timing
        cudaEvent_t start_cuda, stop_cuda;
        cudaEventCreate(&start_cuda);
        cudaEventCreate(&stop_cuda);
        cudaEventRecord(start_cuda);

        // Run the Device code
        multiply<<<BLOCKS, THREADS>>>(d_r, N * N);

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

    write_to_csv(csv_file, N*N, avg_ms);
    std::cout << "Avg duration for " << BLOCKS << " blocks, " << THREADS << " size: " << N << " and equals a bandwidth of " << bw << "GB/s and took " << avg_ms << " ms" << std::endl;

    // #############################################################

    cudaFree(a);
    cudaFree(b);
    cudaFree(d_r);

    csv_file.close();
    
    return 0;
}