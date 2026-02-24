#include <iostream>
#include <vector>
#include <cuda_runtime.h>
#include <cstdlib>
#include <chrono>
#include <time.h>
#include <fstream>

// ---------------------------------------------------------
// Kernel 1: naive atomicMax across all threads
// ---------------------------------------------------------
__global__ void max_gpu(int *a, int *r, int n) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx < n) {
        atomicMax(r, a[idx]);
    }
}

// ---------------------------------------------------------
// Kernel 2: parallel reduction per block, writes one result
//           per block into r[blockIdx.x]
// ---------------------------------------------------------
// ---------------------------------------------------------
// Kernel 2: One pass of the reduction: each thread merges 
//           element i with element i+stride, writing the 
//           result back in-place. No shared memory used — 
//           all accesses go to global memory.
// ---------------------------------------------------------
__global__ void max_reduce_pass(int *a, int n, int stride) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx < stride && idx + stride < n) {
        a[idx] = max(a[idx], a[idx + stride]);
    }
}

// ---------------------------------------------------------
// CPU reference implementation
// ---------------------------------------------------------
void max_cpu(int *a, int *r, int n) {
    *r = INT_MIN;
    for (int i = 0; i < n; i++) {
        if (a[i] > *r)
            *r = a[i];
    }
}

// ---------------------------------------------------------
float measure_cpu(int p) {
    const int N = (int)pow(2, p);
    int* a = new int[N];
    int r;

    srand((unsigned)time(NULL));
    for (int i = 0; i < N; i++)
        a[i] = std::rand() % 10000000;

    const auto start = std::chrono::steady_clock::now();
    max_cpu(a, &r, N);
    const auto end   = std::chrono::steady_clock::now();
    std::chrono::duration<double> elapsed{end - start};
    float ms = (float)(elapsed.count() * 1000.0);

    std::cout << "Max CPU: " << r << std::endl;
    std::cout << "Elapsed time: " << ms << " ms" << std::endl;

    delete[] a;
    return ms;
}

// ---------------------------------------------------------
float measure_gpu(int p) {
    const int N = (int)pow(2, p);
    int* a = new int[N];
    int r = 0;
    int *d_a, *d_r;

    srand((unsigned)time(NULL));
    for (int i = 0; i < N; i++)
        a[i] = std::rand() % 10000000;

    cudaMalloc((void**)&d_a, N * sizeof(int));
    cudaMalloc((void**)&d_r, sizeof(int));

    cudaMemcpy(d_a, a, N * sizeof(int), cudaMemcpyHostToDevice);

    // FIX: initialise result to INT_MIN so atomicMax works correctly
    int init = INT_MIN;
    cudaMemcpy(d_r, &init, sizeof(int), cudaMemcpyHostToDevice);

    cudaEvent_t start_cuda, stop_cuda;
    cudaEventCreate(&start_cuda);
    cudaEventCreate(&stop_cuda);
    cudaEventRecord(start_cuda);

    if (p < 11) {
        max_gpu<<<1, N>>>(d_a, d_r, N);
    } else {
        max_gpu<<<(int)pow(2, p - 10), 1024>>>(d_a, d_r, N);
    }

    // FIX: synchronise BEFORE copying result back, and record stop AFTER sync
    cudaDeviceSynchronize();
    cudaEventRecord(stop_cuda);
    cudaEventSynchronize(stop_cuda);

    float ms = 0;
    cudaEventElapsedTime(&ms, start_cuda, stop_cuda);

    // FIX: copy result only after kernel has finished
    cudaMemcpy(&r, d_r, sizeof(int), cudaMemcpyDeviceToHost);

    std::cout << "Max GPU: " << r << std::endl;
    std::cout << "Elapsed time: " << ms << " ms" << std::endl;

    delete[] a;
    cudaFree(d_a);
    cudaFree(d_r);
    cudaEventDestroy(start_cuda);
    cudaEventDestroy(stop_cuda);

    return ms;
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
        a[i] = std::rand() % 10000000;

    // Copy to device — reduction is done in-place so we
    // work on a copy to preserve the original if needed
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

    // CPU reference
    int cpu_max = INT_MIN;
    for (int i = 0; i < N; i++)
        if (a[i] > cpu_max) cpu_max = a[i];

    std::cout << "GPU max (global mem reduction): " << result  << std::endl;
    std::cout << "CPU max (reference):            " << cpu_max << std::endl;
    std::cout << "Match:                          " << (result == cpu_max ? "YES" : "NO") << std::endl;
    std::cout << "Elapsed time:                   " << ms << " ms" << std::endl;

    delete[] a;
    cudaFree(d_a);
    cudaEventDestroy(start);
    cudaEventDestroy(stop);

    return ms;
}

// ---------------------------------------------------------
void write_to_csv(std::ofstream &csv_file, float r_cpu, float r_gpu, float r_gpu_red) {
    csv_file << r_cpu << "," << r_gpu << "," << r_gpu_red << "\n";
}

void run_measurements(std::ofstream &csv_file) {
    for (int i = 1; i < 20; i++) {
        std::cout << "\n=== POWER OF: " << i << " (N=" << (int)pow(2,i) << ") ===" << std::endl;
        float t_cpu     = measure_cpu(i);
        float t_gpu     = measure_gpu(i);
        float t_gpu_red = measure_gpu_reduction(i);

        // FIX: actually write the results to the CSV
        write_to_csv(csv_file, t_cpu, t_gpu, t_gpu_red);
    }
}

int main() {
    std::ofstream csv_file("data.csv");
    csv_file << "cpu,gpu,gpu_red\n";

    run_measurements(csv_file);

    csv_file.close();
    return 0;
}
