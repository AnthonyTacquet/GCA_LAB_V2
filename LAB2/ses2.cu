#include <iostream>
#include <cuda_runtime.h>
#include <cstdlib>
#include <chrono>
#include <time.h>
#include <fstream>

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
        for (int i = blockDim.x; i > 0; i >>= 1) {
            a[idx] = max(a[idx], a[idx + i]);
            __syncthreads();
        }
    }
    r[blockIdx.x] = a[blockIdx.x * blockDim.x];
}

void max_cpu(int *a, int *r, int n) {
    *r = 0;
    for (int i = 0; i < n; i++) {
        if (a[i] > *r)
            *r = a[i];
    }
}

float measure_cpu(int p) {
    const int N = pow(2, p);
    int a[N];
    int r;
    float ms = 0;

    srand(time(NULL));

    // Initialize host arrays
    for (int i = 0; i < N; i++) {
        a[i] = std::rand() % 10000000;
    }

    const auto start = std::chrono::steady_clock::now();
    max_cpu(a, &r, N);
    const auto end = std::chrono::steady_clock::now();
    std::chrono::duration<double> elapsed_seconds{end-start};

    std::cout << "Max CPU: " << r << " " << std::endl;
    std::cout << "Elapsed time: " << elapsed_seconds.count() *1000 << std::endl;

    cudaFree(d_a);
    cudaFree(d_r);

    return ms;
}

float measure_gpu(int p) {
    const int N = pow(2, p);
    int a[N];
    int r;
    int *d_a;
    int *d_r;
    float ms = 0;

    srand(time(NULL));

    // Initialize host arrays
    for (int i = 0; i < N; i++) {
        a[i] = std::rand() % 10000000;
    }

    // Allocate device memory
    cudaMalloc((void**)&d_a, N * sizeof(int));
    cudaMalloc((void**)&d_r, sizeof(int));

    // Copy data from host to device
    cudaMemcpy(d_a, a, N * sizeof(int), cudaMemcpyHostToDevice);
    int initial_value = INT_MIN;
    cudaMemcpy(d_r, &initial_value, sizeof(int), cudaMemcpyHostToDevice);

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

    if (p < 11){
        max_gpu<<<1, N>>>(d_a, d_r, N);
    } else {
        max_gpu<<<pow(2, p - 10), 1024>>>(d_a, d_r, N);
    }

    cudaMemcpy(&r, d_r, sizeof(int), cudaMemcpyDeviceToHost);

    cudaDeviceSynchronize();
    cudaEventRecord(stop_cuda);
    cudaEventSynchronize(stop_cuda);
    cudaEventElapsedTime(&ms, start_cuda, stop_cuda);

    std::cout << "Max GPU: " << r << " " << std::endl;
    std::cout << "Elapsed time: " << ms << std::endl;

    // Free device memory
    cudaFree(d_a);
    cudaFree(d_r);

    return ms;
}

float measurement_gpu_reduction(int p) {
    const int N = pow(2, p);
    int a[N];
    int r;
    int N_res = pow(2, p - 11);
    int res[N_res];
    int *d_a;
    int *d_res;
    float ms = 0;

    srand(time(NULL));

    // Initialize host arrays
    for (int i = 0; i < N; i++) {
        a[i] = std::rand() % 10000000;
    }

    // Allocate device memory
    cudaMalloc((void**)&d_a, N * sizeof(int));
    cudaMalloc((void**)&d_res, N_res * sizeof(int));

    // Copy data from host to device
    cudaMemcpy(d_a, a, N * sizeof(int), cudaMemcpyHostToDevice);
    int initial_value = INT_MIN;

    const auto start = std::chrono::steady_clock::now();
    max_cpu(a, &r, N);
    const auto end = std::chrono::steady_clock::now();
    std::chrono::duration<double> elapsed_seconds{end-start};

    cudaEvent_t start_cuda, stop_cuda;
    cudaEventCreate(&start_cuda);
    cudaEventCreate(&stop_cuda);
    cudaEventRecord(start_cuda);
    
    if (p < 12){
        max_gpu_reduction<<<1, N/2>>>(d_a, d_res, N);
    } else {
        max_gpu_reduction<<<N_res, 1024>>>(d_a, d_res, N);
    }

    max_cpu(res, &r, N_res);

    cudaMemcpy(res, d_res, N_res * sizeof(int), cudaMemcpyDeviceToHost);

    cudaDeviceSynchronize();
    cudaEventRecord(stop_cuda);
    cudaEventSynchronize(stop_cuda);
    cudaEventElapsedTime(&ms, start_cuda, stop_cuda);

    std::cout << "Max GPU reduction: " << r << " " << std::endl;
    std::cout << "Elapsed time: " << ms << std::endl;

    // Free device memory
    cudaFree(d_a);
    cudaFree(d_res);

    return ms;
}

void write_to_csv(std::ofstream csv_file, float r_cpu, float r_gpu, float r_gpu_red)
{   
      csv_file << r_cpu << "," << r_gpu << "," << r_gpu_red << "," << "\n";
}

void run_measurements(std::ofstream csv_file) {
    int measurements = 5;
    for (int i = 2; i < 20; i++) {
        int r_cpu = 0;
        int r_gpu = 0;
        int r_gpu_red = 0;
        for(int j= 0; j < measurements;j++){
            r_cpu += measurement_cpu(i);
            r_gpu += measurement_gpu(i);
            r_gpu_red += measurement_gpu_reduction(i);
        }
        std::cout<<"Power of: "<<i<<std::endl;
        std::cout<<r_cpu/measurements<<std::endl;
        std::cout<<r_gpu/measurements<<std::endl;
        std::cout<<r_gpu_red/measurements<<std::endl;
        
        write_to_csv(csv_file, r_cpu/measurements, r_gpu/measurements, r_gpu_red/measurements);
    }
}

int main() {
    std::ofstream csv_file;
    csv_file.open("example.csv");
    csv_file << "cpu, gpu, gpu_red,\n";
      
    run_measurements(csv_file)
    
    csv_file.close();
}
