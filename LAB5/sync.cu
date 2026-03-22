#include <iostream>
#include <cuda_runtime.h>
#include <cstdlib>
#include <chrono>
#include <ctime>
#include <fstream>

// OP_TYPE: 0=max, 1=min, 2=sum, 3=prod
template <int OP_TYPE>
__global__ void reduce_pass(float *a, int n, int stride) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx < stride && idx + stride < n) {
        if constexpr (OP_TYPE == 0)      a[idx] = fmaxf(a[idx], a[idx + stride]);
        else if constexpr (OP_TYPE == 1) a[idx] = fminf(a[idx], a[idx + stride]);
        else if constexpr (OP_TYPE == 2) a[idx] = a[idx] + a[idx + stride];
        else if constexpr (OP_TYPE == 3) a[idx] = a[idx] * a[idx + stride];
    }
}

float* create_array(int N) {
    float *a = new float[N];
    for (int i = 0; i < N; i++)
        a[i] = (float)(std::rand() % 100 + 1) / 100.0f;
    return a;
}

template <int OP_TYPE>
void run_reduction(float *d_a, int N) {
    const int THREADS = 1024;
    int active = N;
    while (active > 1) {
        int stride = active / 2;
        int blocks  = (stride + THREADS - 1) / THREADS;
        reduce_pass<OP_TYPE><<<blocks, THREADS>>>(d_a, active, stride);
        cudaDeviceSynchronize();   // sync after each pass — intentionally blocking
        active = stride;
    }
}

template <int OP_TYPE>
void measure(int p) {
    const int N = 1 << p;
    float *h_a  = create_array(N);
    float *d_a;
    cudaMalloc(&d_a, N * sizeof(float));

    // Blocking copy — CPU waits for transfer to finish before continuing
    cudaMemcpy(d_a, h_a, N * sizeof(float), cudaMemcpyHostToDevice);

    float result = 0.0f;
    run_reduction<OP_TYPE>(d_a, N);
    cudaMemcpy(&result, d_a, sizeof(float), cudaMemcpyDeviceToHost);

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

        float avg_time = 0.0f;
        for (int r = 0; r < REPEATS; r++) {
            const auto start = std::chrono::steady_clock::now();

            // Sequential: each operation fully completes before the next starts
            measure<0>(p);   // max
            measure<1>(p);   // min
            measure<2>(p);   // sum
            measure<3>(p);   // prod

            const auto end = std::chrono::steady_clock::now();
            std::chrono::duration<double> elapsed{end - start};
            avg_time += (float)(elapsed.count() * 1000.0);
        }

        avg_time /= REPEATS;
        std::cout << "Avg time synchronous: " << avg_time << " ms\n";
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
