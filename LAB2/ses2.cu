#include <iostream>
#include <cuda_runtime.h>
#include <cstdlib>
#include <chrono>

// CUDA kernel to add two arrays
__global__ void max_gpu(int *a, int *r, int n) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx < n) {
        atomicMax(r, a[idx]);
    }
}

__global__ void max_gpu_reduction(int *a, int *r, int n) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx < n) {
        // Shift naar recht is delen door 2, beetje sneller dan /= 2
        for (int i = blockDim.x / 2; i > 0; i >>= 1) {
            a[idx] = max(a[idx], a[idx + i]);
        }
    }
    *r = a[0];
}

void max_cpu(int *a, int *r, int n) {
    *r = 0;
    for (int i = 0; i < n; i++) {
        if (a[i] > *r)
            *r = a[i];
    }
}

int main() {
    const int p = 8;
    const int N = pow(2, p);
    int a[N];
    int r;
    int *d_a;
    int *d_r;
    float ms = 0;

    // Initialize host arrays
    for (int i = 0; i < N; i++) {
        a[i] = std::rand() % 100;
    }

    // Allocate device memory
    cudaMalloc((void**)&d_a, N * sizeof(int));
    cudaMalloc((void**)&d_r, sizeof(int));

    // Copy data from host to device
    cudaMemcpy(d_a, a, N * sizeof(int), cudaMemcpyHostToDevice);
    int initial_value = INT_MIN;
    cudaMemcpy(d_r, &initial_value, sizeof(int), cudaMemcpyHostToDevice);

    // Print results
    std::cout << "Original: ";
    for (int i = 0; i < N; i++) {
        std::cout << a[i] << " ";
    }
    std::cout << std::endl;

    const auto start = std::chrono::steady_clock::now();
    max_cpu(a, &r, N);
    const auto end = std::chrono::steady_clock::now();
    std::chrono::duration<double> elapsed_seconds{end-start};

    std::cout << "Max CPU: " << r << " " << std::endl;
    std::cout << "Elapsed time: " << elapsed_seconds.count() *1000 << std::endl;

    cudaEvent_t start_cuda, stop_cuda;
    cudaEventCreate(&start_cuda);
    cudaEventCreate(&stop_cuda);
    cudaEventRecord(start_cuda);

    max_gpu<<<1, N>>>(d_a, d_r, N);
    cudaMemcpy(&r, d_r, sizeof(int), cudaMemcpyDeviceToHost);

    cudaDeviceSynchronize();
    cudaEventRecord(stop_cuda);
    cudaEventSynchronize(stop_cuda);
    cudaEventElapsedTime(&ms, start_cuda, stop_cuda);

    std::cout << "Max GPU: " << r << " " << std::endl;
    std::cout << "Elapsed time: " << ms << std::endl;

    cudaEventCreate(&start_cuda);
    cudaEventCreate(&stop_cuda);
    cudaEventRecord(start_cuda);

    max_gpu_reduction<<<1, N>>>(d_a, d_r, N);
    cudaMemcpy(&r, d_r, sizeof(int), cudaMemcpyDeviceToHost);

    cudaDeviceSynchronize();
    cudaEventRecord(stop_cuda);
    cudaEventSynchronize(stop_cuda);
    cudaEventElapsedTime(&ms, start_cuda, stop_cuda);

    std::cout << "Max GPU reduction: " << r << " " << std::endl;
    std::cout << "Elapsed time: " << ms << std::endl;

    // Free device memory
    cudaFree(d_a);
    cudaFree(d_r);

    return 0;
}
