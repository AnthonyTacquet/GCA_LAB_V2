#include <cstdint>
#include <iostream>  

__global__ void invert(int *a, int *r, int n) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;

    for (int i = 0; i < 2; i++) {
        if (idx + (i * blockDim.x) < n) {
            r[idx + (i * blockDim.x)] = a[idx + (i * blockDim.x)] + 1;
        }
    }
}

int main() {
    const int N = 16;
    int a[N], r[N];
    int *d_a, *d_r;

    // Initialize host arrays
    for (int i = 0; i < N; i++) {
        a[i] = i;
    }

    // Allocate device memory
    cudaMalloc((void**)&d_a, N * sizeof(int));
    cudaMalloc((void**)&d_r, N * sizeof(int));

    // Copy data from host to device
    cudaMemcpy(d_a, a, N * sizeof(int), cudaMemcpyHostToDevice);

    // Launch kernel (1 block of N threads)
    invert<<<1, 12>>>(d_a, d_r, N);

    // Copy result back to host
    cudaMemcpy(r, d_r, N * sizeof(int), cudaMemcpyDeviceToHost);

    // Print results
    std::cout << "Original: \t";
    for (int i = 0; i < N; i++) {
        std::cout << a[i] << " ";
    }
    std::cout << std::endl;
    std::cout << "Result: \t";
    for (int i = 0; i < N; i++) {
        std::cout << r[i] << " ";
    }
    std::cout << std::endl;

    // Free device memory
    cudaFree(d_a);
    cudaFree(d_r);

    return 0;
}