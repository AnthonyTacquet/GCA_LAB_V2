#include <cstdint>
#include <iostream>
#include <fstream>
#include <vector>
#include <cmath>
#include <ctime>

__global__ void multiply(int *r, int *a, int *b, int n, int N) {
    extern __shared__ int shared[];
    int idx = threadIdx.x;

    if (idx < n) {
        shared[idx]         = a[idx];        // load a
        shared[n + idx]     = b[idx];        // load b
        shared[2 * n + idx] = 0;             // zero result partition
    }
    __syncthreads();

    if (idx < n) {
        int row_r = idx / N;
        int col_r = idx % N;
        for (int i = 0; i < N; i++) {
            shared[2 * n + idx] += shared[row_r * N + i] * shared[n + i * N + col_r];
        }
    }
    __syncthreads();

    if (idx < n) {
        r[idx] = shared[2 * n + idx];
    }
}

void write_to_csv(std::ofstream &csv_file, int n_times_n, float ms) {
    csv_file << n_times_n << "," << ms << "\n";
}

int main(void) {
    int *d_a, *d_b, *d_r;
    std::ofstream csv_file("data_shared.csv");
    csv_file << "n_times_n,ms\n";

    int p_max = 5;
    int COUNT = 20;

    for (int p = 1; p <= p_max; p++) {
        int N = 1 << p;   // 2^p
        int n = N * N;
        float total_ms = 0;

        std::vector<int> matrixa(n), matrixb(n);
        srand((unsigned)time(NULL));
        for (int i = 0; i < n; i++) {
            matrixa[i] = rand() % 100;
            matrixb[i] = rand() % 100 + 1;
        }

        cudaMalloc((void**)&d_a, n * sizeof(int));
        cudaMalloc((void**)&d_b, n * sizeof(int));
        cudaMalloc((void**)&d_r, n * sizeof(int));
        cudaMemcpy(d_a, matrixa.data(), n * sizeof(int), cudaMemcpyHostToDevice);
        cudaMemcpy(d_b, matrixb.data(), n * sizeof(int), cudaMemcpyHostToDevice);

        for (int i = 0; i < COUNT; i++) {
            cudaEvent_t start_cuda, stop_cuda;
            cudaEventCreate(&start_cuda);
            cudaEventCreate(&stop_cuda);
            cudaEventRecord(start_cuda);

            multiply<<<1, n, 3 * n * sizeof(int)>>>(d_r, d_a, d_b, n, N);

            cudaEventRecord(stop_cuda);
            cudaEventSynchronize(stop_cuda);
            float ms;
            cudaEventElapsedTime(&ms, start_cuda, stop_cuda);
            total_ms += ms;
            cudaEventDestroy(start_cuda);
            cudaEventDestroy(stop_cuda);
        }

        float avg_ms = total_ms / COUNT;
        float bytes_transferred = n * 4;
        double bw = (bytes_transferred / (avg_ms * pow(10, 6)));
        write_to_csv(csv_file, n, avg_ms);
        std::cout << "Shared | N=" << N << "  avg=" << avg_ms
                  << " ms  bw=" << bw << " GB/s" << std::endl;

        cudaFree(d_a);
        cudaFree(d_b);
        cudaFree(d_r);
    }

    csv_file.close();
    return 0;
}