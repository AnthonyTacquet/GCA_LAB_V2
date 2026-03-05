
#include <cstdint>      // Data types
#include <iostream>     // File operations
#include <fstream>
#include <vector>
#include <time.h>

#define N 64

__global__ void copy(float *a, float *r, int n) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;

    if (idx < n) {
        r[idx] = a[idx];
    }
}

int main (void) {
    float *d_a, *d_r;

    // Read the image
    std::vector<float> matrix;
    srand((unsigned)time(NULL));

    for (int i = 0; i < N * N; i++){
        float randomValue = static_cast<float>(std::rand()) / RAND_MAX * 100; // Generates between 0 and 100
        randomValue = std::round(randomValue * 100.0f) / 100.0f;
        matrix.push_back(randomValue);
    }

    // Allocate output
    std::vector<float> res(N * N);

    // Allocate Device memory
    cudaMalloc((void**)&d_a, N * N * sizeof(float));
    cudaMalloc((void**)&d_r, N * N * sizeof(float));

    cudaMemcpy(d_a, matrix.data(), N * N * sizeof(float), cudaMemcpyHostToDevice);

    if ((N * N) <= 1024) {
        copy<<<1, (N * N)>>>(d_a, d_r, N * N);
    } else {
        copy<<<(N * N) / 1024 + 1, 1024>>>(d_a, d_r, N * N);
    }

    cudaMemcpy(res.data(), d_r, N * N * sizeof(float), cudaMemcpyDeviceToHost);

    std::cout << "SIZE MATRIX: " << matrix.size() << std::endl;

    for (int i = 0; i < matrix.size(); i++){
        std::cout << matrix[i] << ", ";
    }

    std::cout << std::endl;

    std::cout << "SIZE RES: " << res.size() << std::endl;

    for (int i = 0; i < res.size(); i++){
        std::cout << res[i] << ", ";
    }

    std::cout << std::endl;

    cudaFree(d_a);
    cudaFree(d_r);
    
    return 0;
}