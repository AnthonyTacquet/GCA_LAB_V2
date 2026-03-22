#include <iostream>
#include <vector>
#include <cuda_runtime.h>
#include <cstdlib>
#include <chrono>
#include <time.h>
#include <fstream>

template <int OP_TYPE>
__global__ void reduce_pass(int *a, int n, int stride) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx < stride && idx + stride < n) {
        if constexpr(OP_TYPE == 0) {
            a[idx] = max(a[idx], a[idx + stride]);
        } else if constexpr(OP_TYPE == 1) {
            a[idx] = min(a[idx], a[idx + stride]);
        } else if constexpr(OP_TYPE == 2) {
            a[idx] = a[idx] + a[idx + stride];
        } else if constexpr(OP_TYPE == 3) {
            a[idx] = a[idx] * a[idx + stride];
        }
    }
}

int* create_array(int N) {
    int *a;
    cudaMallocHost(&a, N * sizeof(int));

    for (int i = 0; i < N; i++)
        a[i] = (std::rand() % 10) + 1;

    return a;
}

template <int OP_TYPE>
void run_reduction(int *d_a, int N, int *out, cudaStream_t stream) {
    const int THREADS = 1024;
    int active = N;

    while (active > 1) {
        int stride = active / 2;
        int blocks = (stride + THREADS - 1) / THREADS;

        reduce_pass<OP_TYPE><<<blocks, THREADS, 0, stream>>>(d_a, active, stride);

        if (active % 2 != 0) {
            reduce_pass<OP_TYPE><<<1, 1, 0, stream>>>(d_a, active, stride);
        }

        active = stride;
    }

    cudaMemcpyAsync(out, d_a, sizeof(int), cudaMemcpyDeviceToHost, stream);
}

template <int OP_TYPE>
void measure(int p, cudaStream_t stream) {
    const int N = 1 << p;

    int *h_a = create_array(N);

    int *d_a;
    cudaMalloc(&d_a, N * sizeof(int));

    int *result;
    cudaMallocHost(&result, sizeof(int));

    cudaMemcpyAsync(d_a, h_a, N * sizeof(int), cudaMemcpyHostToDevice, stream);

    run_reduction<OP_TYPE>(d_a, N, result, stream);

    cudaStreamSynchronize(stream);

    cudaFreeHost(result);
    cudaFree(d_a);
    cudaFreeHost(h_a);
}

void write_csv(std::ofstream &f, int N, float avg_time) {
    f << N << "," << avg_time << "\n";
}

void run_measurements(std::ofstream &csv_file) {
    const int REPEATS = 5;

    cudaStream_t stream;
    cudaStreamCreate(&stream);

    for (int p = 1; p <= 20; p++) {
        const int N = 1 << p;
        std::cout << "\n=== p=" << p << "  N=" << N << " ===\n";

        float avg_time = 0;

        for (int r = 0; r < REPEATS; r++) {
            const auto start = std::chrono::steady_clock::now();

            measure<0>(p, stream);
            measure<1>(p, stream);
            measure<2>(p, stream);
            measure<3>(p, stream);

            const auto end = std::chrono::steady_clock::now();
            std::chrono::duration<double> elapsed{end - start};

            avg_time += (float)(elapsed.count() * 1000.0);
        }

        avg_time = avg_time / REPEATS;

        std::cout << "Avg time async: " << avg_time << std::endl;

        write_csv(csv_file, N, avg_time);
    }

    cudaStreamDestroy(stream);
}

int main() {
    std::srand((unsigned)std::time(nullptr));

    std::ofstream csv("data_async.csv");
    csv << "N,avg_time\n";

    run_measurements(csv);

    csv.close();
    return 0;
}