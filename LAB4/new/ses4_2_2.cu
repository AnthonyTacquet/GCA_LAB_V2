
#include <cstdint>      // Data types
#include <iostream>     // File operations
#include <fstream>
#include <vector>
#include <time.h>

__global__ void multiply(int *a, int *b, int *r, int n, int N) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;

    __shared__ int shared[3 * (N * N)];
    shared[idx] = a[idx];
    shared[(N * N) + idx] = b[idx];
    __syncthreads();

    int row_r = idx / N;
    int col_r = idx % N;

    if (idx < n) {
        for(int i = 0; i < N; i++){
           //r[idx] += a[row_r * N + i] * b[i * N + col_r];
           shared[2 * (N * N) + idx] += shared[row_r * N + i] * shared[(N * N) + (i * N + col_r)];
        }
    }

    r[idx] = shared[2 * (N * N) + idx];
}

void write_to_csv(std::ofstream &csv_file, int n_times_n, float ms) {
    csv_file << n_times_n << "," << ms << "\n";
}

int main (void) {
    float *d_a, *d_b, *d_r;
    int N = 2;

    std::ofstream csv_file("data_ses4_2_2.csv");
    csv_file << "n_times_n,ms\n";

    // #############################################################

    int MAX_BLOCKS = 5;
    int BLOCKS = 10;

    int p = 1;
    int p_max = 9;

    int THREADS = 1024;
    int COUNT = 20;

    for ( ; p <= p_max; p++) {
        N = pow(2, p);
        float total_ms = 0;

        // Create matrix
        std::vector<float> matrixa;
        std::vector<float> matrixb;
        srand((unsigned)time(NULL));

        for (int i = 0; i < N * N; i++){
            float randomValue = static_cast<float>(std::rand()) / RAND_MAX * 100; // Generates between 0 and 100
            randomValue = std::round(randomValue * 100.0f) / 100.0f;
            matrixa.push_back(randomValue);
            matrixb.push_back(randomValue + 1);
        }

        // Allocate output
        std::vector<float> res(N * N);

        // Allocate Device memory
        cudaMalloc((void**)&d_a, N * N * sizeof(float));
        cudaMalloc((void**)&d_b, N * N * sizeof(float));
        cudaMalloc((void**)&d_r, N * N * sizeof(float));

        cudaMemcpy(d_a, matrixa.data(), N * N * sizeof(float), cudaMemcpyHostToDevice);
        cudaMemcpy(d_b, matrixb.data(), N * N * sizeof(float), cudaMemcpyHostToDevice);

        // take an average
        for (int i = 0; i < COUNT; i++) {
            // Start Timing
            cudaEvent_t start_cuda, stop_cuda;
            cudaEventCreate(&start_cuda);
            cudaEventCreate(&stop_cuda);
            cudaEventRecord(start_cuda);

            // Run the Device code
            multiply<<<BLOCKS, THREADS>>>(d_a, d_b, d_r, N * N, N);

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
    }

    // #############################################################

    cudaFree(d_a);
    cudaFree(d_b);
    cudaFree(d_r);

    csv_file.close();
    
    return 0;
}