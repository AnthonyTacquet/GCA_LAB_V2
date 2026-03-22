#include <cstdint>
#include <iostream>
#include <fstream>
#include <vector>
#include <cmath>
#include <ctime>

#define MAX_N 64
__constant__ int const_a[MAX_N * MAX_N];
__constant__ int const_b[MAX_N * MAX_N];

__global__ void multiply(int *r, int n, int N) {
    int idx   = threadIdx.x + blockIdx.x * blockDim.x;
    int row_r = idx / N;
    int col_r = idx % N;
    if (idx < n) {
        for (int i = 0; i < N; i++) {
            r[idx] += const_a[row_r * N + i] * const_b[i * N + col_r];
        }
    }
}

void write_to_csv(std::ofstream &csv_file, int n_times_n, float ms) {
    csv_file << n_times_n << "," << ms << "\n";
}

int main(void) {
    int *d_r;
    std::ofstream csv_file("data_constant.csv");
    csv_file << "n_times_n,ms\n";

    int p_max   = 6;
    int THREADS = 1024;
    int COUNT   = 20;

    for (int p = 1; p <= p_max; p++) {
        int N = 1 << p;
        int n = N * N;
        float total_ms = 0;

        std::vector<int> matrixa(n), matrixb(n);
        srand((unsigned)time(NULL));
        for (int i = 0; i < n; i++) {
            matrixa[i] = rand() % 100;
            matrixb[i] = rand() % 100 + 1;
        }

        cudaMemcpyToSymbol(const_a, matrixa.data(), n * sizeof(int));
        cudaMemcpyToSymbol(const_b, matrixb.data(), n * sizeof(int));

        cudaMalloc((void**)&d_r, n * sizeof(int));

        int BLOCKS = (n + THREADS - 1) / THREADS;

        for (int i = 0; i < COUNT; i++) {
            cudaMemset(d_r, 0, n * sizeof(int));

            cudaEvent_t start_cuda, stop_cuda;
            cudaEventCreate(&start_cuda);
            cudaEventCreate(&stop_cuda);
            cudaEventRecord(start_cuda);

            multiply<<<BLOCKS, THREADS>>>(d_r, n, N);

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
        std::cout << "Const  | N=" << N << "  avg=" << avg_ms
                  << " ms  bw=" << bw << " GB/s" << std::endl;

        cudaFree(d_r);
    }

    csv_file.close();
    return 0;
}