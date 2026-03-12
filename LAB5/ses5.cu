#include <iostream>
#include <vector>
#include <cuda_runtime.h>
#include <cstdlib>
#include <chrono>
#include <time.h>
#include <fstream>

#define OP_SUM 0
#define OP_MAX 1
#define OP_MIN 2
#define OP_PROD 3

#ifndef KERNEL_TYPE
#define KERNEL_TYPE OP_SUM
#endif

__global__ void max_reduce_pass(int *a, int n, int stride) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx < stride && idx + stride < n) {
        #if KERNEL_TYPE == OP_MAX
            a[idx] = max(a[idx], a[idx + stride]);
        #elif KERNEL_TYPE == OP_MIN
            a[idx] = min(a[idx], a[idx + stride]);
        #elif KERNEL_TYPE == OP_SUM
            a[idx] = a[idx] + a[idx + stride];
        #elif KERNEL_TYPE == OP_PROD
            a[idx] = a[idx] * a[idx + stride];
        #endif
    }
}


int max_gpu_reduction_global(int *d_a, int n) {
    const int THREADS = 1024;
    int active = n;  // number of live elements this pass

    while (active > 1) {
        int stride  = active / 2;
        int blocks  = (stride + THREADS - 1) / THREADS;
        max_reduce_pass<<<blocks, THREADS>>>(d_a, active, stride);
        cudaDeviceSynchronize();  // barrier between passes

        // If active was odd the last element has no partner yet;
        // copy it into slot 0 so it isn't lost.
        // Should be unnecessary since we always use 2^p
        if (active % 2 != 0) {
            // reuse a single-thread kernel call for the straggler
            max_reduce_pass<<<1, 1>>>(d_a, active, stride);
            cudaDeviceSynchronize();
        }
        active = stride;
    }

    int result;
    cudaMemcpy(&result, d_a, sizeof(int), cudaMemcpyDeviceToHost);
    return result;
}


// ---------------------------------------------------------
float measure_gpu_reduction(int p) {
    const int N = 1 << p;   // 2^20 = ~1M elements

    int *a = new int[N];
    srand((unsigned)time(NULL));
    for (int i = 0; i < N; i++)
        a[i] = (std::rand() % 10) + 1;

    if (p == 4) {
        for (int i = 0; i < N; i++) {
            std::cout << a[i] << ", ";
        }

        std::cout << std::endl;
    }

    // Copy to device, reduction is done in-place so we
    int *d_a;
    cudaMalloc(&d_a, N * sizeof(int));
    cudaMemcpy(d_a, a, N * sizeof(int), cudaMemcpyHostToDevice);

    // Time the reduction
    cudaEvent_t start, stop;
    cudaEventCreate(&start);
    cudaEventCreate(&stop);
    cudaEventRecord(start);

    int result = max_gpu_reduction_global(d_a, N);

    cudaEventRecord(stop);
    cudaEventSynchronize(stop);

    float ms = 0;
    cudaEventElapsedTime(&ms, start, stop);


    std::cout << "GPU max (global mem reduction): " << result  << std::endl;
    std::cout << "Elapsed time:                   " << ms << " ms" << std::endl;

    delete[] a;
    cudaFree(d_a);
    cudaEventDestroy(start);
    cudaEventDestroy(stop);

    return ms;
}

void write_to_csv(std::ofstream &csv_file, int N, float r_gpu_red) {
    csv_file << N << "," << r_gpu_red << "\n";
}

void run_measurements(std::ofstream &csv_file) {
    for (int i = 1; i < 20; i++) {
        std::cout << "\n=== POWER OF: " << i << " (N=" << (int)pow(2,i) << ") ===" << std::endl;

        int count = 5;
        float avg_t_gpu_red = 0;
        const int N = 1 << i;   // 2^20 = ~1M elements

        for (int j = 0; j < count; j++){
            avg_t_gpu_red += measure_gpu_reduction(i);
        }

        write_to_csv(csv_file, N, avg_t_gpu_red/count);
    }
}

int main() {
    const char* name;
    #if KERNEL_TYPE == OP_MAX
        name = "max";
    #elif KERNEL_TYPE == OP_MIN
        name = "min";
    #elif KERNEL_TYPE == OP_SUM
        name = "sum";
    #elif KERNEL_TYPE == OP_PROD
        name = "prod";
    #endif
    
    std::ofstream csv_file(std::string("data_") + name + ".csv");
    csv_file << "N,gpu_red\n";

    std::cout << "==== OPERATION: " << name << " ====" << std::endl;

    run_measurements(csv_file);

    csv_file.close();
    return 0;
}
