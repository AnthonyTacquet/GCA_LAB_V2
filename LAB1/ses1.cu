#include <iostream>
#include <cuda_runtime.h>

// CUDA kernel to add two arrays
__global__ void flip(int *a, int *b, int n) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx < n) {
        b[idx] = a[n - idx - 1];
    }
}

int main() {
    const int N = 9;
    int a[N], b[N];
    int *d_a, *d_b;

    // Initialize host arrays
    for (int i = 0; i < N; i++) {
        a[i] = i;
    }

    // Allocate device memory
    cudaMalloc((void**)&d_a, N * sizeof(int));
    cudaMalloc((void**)&d_b, N * sizeof(int));

    // Copy data from host to device
    cudaMemcpy(d_a, a, N * sizeof(int), cudaMemcpyHostToDevice);

    // Launch kernel (1 block of N threads)
    flip<<<1, N>>>(d_a, d_b, N);

    // Copy result back to host
    cudaMemcpy(b, d_b, N * sizeof(int), cudaMemcpyDeviceToHost);

    // Print results
    std::cout << "Original: \t";
    for (int i = 0; i < N; i++) {
        std::cout << a[i] << " ";
    }
    std::cout << std::endl;
    std::cout << "Result: \t";
    for (int i = 0; i < N; i++) {
        std::cout << b[i] << " ";
    }
    std::cout << std::endl;

    // Free device memory
    cudaFree(d_a);
    cudaFree(d_b);

    return 0;
}
