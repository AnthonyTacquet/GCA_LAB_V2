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
    int *a = new int[N];
    for (int i = 0; i < N; i++)
        a[i] = (std::rand() % 10) + 1;

    return a;
}

template <int OP_TYPE>
void run_reduction(int *d_a, int N, int *out) {
    const int THREADS = 1024;
    int active = N;

    while (active > 1) {
        int stride = active / 2;
        int blocks = (stride + THREADS - 1) / THREADS;
        reduce_pass<OP_TYPE><<<blocks, THREADS>>>(d_a, active, stride);
        cudaDeviceSynchronize();

        // If active was odd the last element has no partner yet;
        // copy it into slot 0 so it isn't lost.
        // Should be unnecessary since we always use 2^p
        if (active % 2 != 0) {
            // reuse a single-thread kernel call for the straggler
            reduce_pass<OP_TYPE><<<1, 1>>>(d_a, active, stride);
            cudaDeviceSynchronize();
        }
        active = stride;
    }
    cudaMemcpy(out, d_a, sizeof(int), cudaMemcpyDeviceToHost);
}

template <int OP_TYPE>
void measure(int p) {
    const int N = 1 << p;

    int *h_a = create_array(N);

    int *d_a;
    cudaMalloc(&d_a, N * sizeof(int));
    cudaMemcpy(d_a, h_a, N * sizeof(int), cudaMemcpyHostToDevice);

    int result = 0;
    run_reduction<OP_TYPE>(d_a, N, &result);

    delete[] h_a;
    cudaFree(d_a);
}


void write_csv(std::ofstream &f, int N, float avg_time) {
    f << N << "," << avg_time << "\n";
}

void run_measurements(std::ofstream &csv_file) {
    const int REPEATS = 5;

    for (int p = 1; p <= 20; p++) {
        const int N = 1 << p;
        std::cout << "\n=== p=" << p << "  N=" << N << " ===\n";

        float avg_time = 0;

        for (int r = 0; r < REPEATS; r++) {
            const auto start = std::chrono::steady_clock::now();

            measure<0>(p);
            measure<1>(p);
            measure<2>(p);
            measure<3>(p);

            const auto end = std::chrono::steady_clock::now();
            std::chrono::duration<double> elapsed{end - start};
            avg_time += (float)(elapsed.count() * 1000.0);
        }
        avg_time = avg_time / REPEATS;

        std::cout << "Avg time synchronous: " << avg_time << std::endl;

        write_csv(csv_file, N, avg_time);
    }
}


int main() {
    std::srand((unsigned)std::time(nullptr));

    std::ofstream csv("data_sync.csv");
    csv << "N,avg_time\n";

    run_measurements(csv);

    csv.close();
    return 0;
}

