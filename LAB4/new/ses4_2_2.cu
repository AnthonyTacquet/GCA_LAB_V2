
#include <cstdint>      // Data types
#include <iostream>     // File operations
#include <fstream>
#include <vector>
#include <time.h>

#define N 32
#define M 32

__global__ void multiply(int *a, int *b, int *r, int n) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;

    __shared__ int shared[3 * (M * N)];
    shared[idx] = a[idx];
    shared[(M * N) + idx] = b[idx];
    __syncthreads();

    int row_r = idx / N;
    int col_r = idx % N;

    if (idx < n) {
        for(int i = 0; i < N; i++){
           //r[idx] += a[row_r * N + i] * b[i * N + col_r];
           shared[2 * (M * N) + idx] += shared[row_r * N + i] * shared[(M * N) + (i * N + col_r)];
        }
    }

    r[idx] = shared[2 * (M * N) + idx];
}

int main (void) {
    int *d_a,*d_b, *d_r;

    // Read the image
    std::vector<int> matrixa;
    srand((unsigned)time(NULL));


    std::vector<int> matrixb;

    for (int i = 0; i < N * M; i++) {
        int randomValue = std::rand() % 101; // Generates a number between 0 and 100
        matrixa.push_back(randomValue);
        matrixb.push_back(randomValue + 1);
    }

    // Allocate output
    std::vector<int> res(N * M);

    // Allocate Device memory
    cudaMalloc((void**)&d_a, N * M * sizeof(int));
    cudaMalloc((void**)&d_b, N * M * sizeof(int));
    cudaMalloc((void**)&d_r, N * M * sizeof(int));

    cudaMemcpy(d_a, matrixa.data(), N * M * sizeof(int), cudaMemcpyHostToDevice);
    cudaMemcpy(d_b, matrixb.data(), N * M * sizeof(int), cudaMemcpyHostToDevice);

    cudaEvent_t start_cuda, stop_cuda;
    cudaEventCreate(&start_cuda);
    cudaEventCreate(&stop_cuda);
    cudaEventRecord(start_cuda);

    multiply<<<1,N*M>>>(d_a, d_b,d_r, N * M);

    cudaEventRecord(stop_cuda);
    cudaEventSynchronize(stop_cuda);
    float ms;
    cudaEventElapsedTime(&ms, start_cuda, stop_cuda);

    cudaMemcpy(res.data(), d_r, N * M * sizeof(int), cudaMemcpyDeviceToHost);

    std::cout << "SIZE MATRIX: " << matrixa.size() << std::endl;


    for (int row = 0; row < N; row++){
        for (int col = 0; col < M; col++){
            std::cout << matrixa[row * N + col]  << "\t";
        }
        std::cout << std::endl;
    }
    std::cout << "SIZE MATRIX B: " << matrixb.size() << std::endl;


    for (int row = 0; row < N; row++){
        for (int col = 0; col < M; col++){
            std::cout << matrixb[row * N + col]  << "\t";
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

    std::cout << "TIME: " << ms << std::endl;

    cudaFree(d_a);
    cudaFree(d_b);
    cudaFree(d_r);
    
    return 0;
}