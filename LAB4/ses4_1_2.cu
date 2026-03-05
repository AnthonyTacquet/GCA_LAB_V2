
#include <cstdint>      // Data types
#include <iostream>     // File operations
#include <fstream>
#include <vector>
#include <time.h>

#define N 64
#define M 64

__global__ void transpose(float *a, float *r, int n) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;

    int row = idx / N;
    int col = idx % N;
    if (idx < n) {
        r[idx] = a[col*N+row];
    }
}

int main (void) {
    float *d_a, *d_r;

    // Read the image
    std::vector<float> matrix;
    srand((unsigned)time(NULL));

    for (int i = 0; i < N * M; i++){
        float randomValue = static_cast<float>(std::rand()) / RAND_MAX * 100; // Generates between 0 and 100
        randomValue = std::round(randomValue * 100.0f) / 100.0f;
        matrix.push_back(randomValue);
    }

    // Allocate output
    std::vector<float> res(N * M);

    // Allocate Device memory
    cudaMalloc((void**)&d_a, N * M * sizeof(float));
    cudaMalloc((void**)&d_r, N * M * sizeof(float));

    cudaMemcpy(d_a, matrix.data(), N * M * sizeof(float), cudaMemcpyHostToDevice);

    if ((N * N) <= 1024) {
        transpose<<<1, (N * N)>>>(d_a, d_r, N * N);
    } else {
        transpose<<<(N * N) / 1024 + 1, 1024>>>(d_a, d_r, N * N);
    }


    cudaMemcpy(res.data(), d_r, N * M * sizeof(float), cudaMemcpyDeviceToHost);

    std::cout << "SIZE MATRIX: " << matrix.size() << std::endl;


    for (int row = 0; row < N; row++){
        for (int col = 0; col < M; col++){
            std::cout << matrix[row * N + col]  << "\t";
        }
        std::cout << std::endl;
    }


    std::cout << "SIZE RES: " << res.size() << std::endl;

    for (int row = 0; row < M; row++){
        for (int col = 0; col < N; col++){
            std::cout << res[row * M + col]  << "\t";
        }
        std::cout << std::endl;
    }


    cudaFree(d_a);
    cudaFree(d_r);
    
    return 0;
}