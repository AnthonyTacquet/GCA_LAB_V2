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
    float *a;
    cudaMallocHost(&a, N * sizeof(float));   // pinned allocation
    for (int i = 0; i < N; i++)
        a[i] = (float)(std::rand() % 100 + 1) / 100.0f;
    return a;
}

// Enqueues all kernel passes onto the given stream — does NOT synchronize
template <int OP_TYPE>
void launch_reduction(float *d_a, int N, float *d_result, cudaStream_t stream) {
    const int THREADS = 1024;
    int active = N;
    while (active > 1) {
        int stride = active / 2;
        int blocks  = (stride + THREADS - 1) / THREADS;
        // FIX: kernel launched on stream, no DeviceSynchronize between passes
        reduce_pass<OP_TYPE><<<blocks, THREADS, 0, stream>>>(d_a, active, stride);
        active = stride;
    }
    // Async copy of the single result element back to host
    cudaMemcpyAsync(d_result, d_a, sizeof(float), cudaMemcpyDeviceToHost, stream);
}

void run_measurements(std::ofstream &csv_file) {
    const int REPEATS = 5;
    const int OPS     = 4;

    for (int p = 1; p <= 20; p++) {
        const int N = 1 << p;
        std::cout << "\n=== p=" << p << "  N=" << N << " ===\n";

        float avg_time = 0.0f;
        for (int r = 0; r < REPEATS; r++) {

            // --- Allocate per-operation resources ---
            cudaStream_t streams[OPS];
            float *d_arrays[OPS];
            float *h_arrays[OPS];
            float *d_results[OPS];   // pinned result slots

            for (int op = 0; op < OPS; op++) {
                cudaStreamCreate(&streams[op]);
                cudaMalloc(&d_arrays[op],  N * sizeof(float));
                cudaMallocHost(&d_results[op], sizeof(float));
            }

            const auto start = std::chrono::steady_clock::now();

            // --- Pipeline: create array[op] on CPU, then fire async GPU work,
            //     then immediately start creating array[op+1] on CPU.
            //     This is the overlap the slide asks for. ---

            // Prepare first array before the loop so each iteration can
            // overlap GPU work from op-1 with CPU prep for op.
            h_arrays[0] = create_array(N);
            cudaMemcpyAsync(d_arrays[0], h_arrays[0], N * sizeof(float),
                            cudaMemcpyHostToDevice, streams[0]);
            launch_reduction<0>(d_arrays[0], N, d_results[0], streams[0]);

            h_arrays[1] = create_array(N);   // CPU runs while GPU processes op 0
            cudaMemcpyAsync(d_arrays[1], h_arrays[1], N * sizeof(float),
                            cudaMemcpyHostToDevice, streams[1]);
            launch_reduction<1>(d_arrays[1], N, d_results[1], streams[1]);

            h_arrays[2] = create_array(N);   // CPU runs while GPU processes op 0,1
            cudaMemcpyAsync(d_arrays[2], h_arrays[2], N * sizeof(float),
                            cudaMemcpyHostToDevice, streams[2]);
            launch_reduction<2>(d_arrays[2], N, d_results[2], streams[2]);

            h_arrays[3] = create_array(N);   // CPU runs while GPU processes op 0,1,2
            cudaMemcpyAsync(d_arrays[3], h_arrays[3], N * sizeof(float),
                            cudaMemcpyHostToDevice, streams[3]);
            launch_reduction<3>(d_arrays[3], N, d_results[3], streams[3]);

            // FIX: ONE synchronization point at the very end for all streams
            for (int op = 0; op < OPS; op++)
                cudaStreamSynchronize(streams[op]);

            const auto end = std::chrono::steady_clock::now();
            std::chrono::duration<double> elapsed{end - start};
            avg_time += (float)(elapsed.count() * 1000.0);

            // --- Cleanup ---
            for (int op = 0; op < OPS; op++) {
                cudaFreeHost(h_arrays[op]);
                cudaFree(d_arrays[op]);
                cudaFreeHost(d_results[op]);
                cudaStreamDestroy(streams[op]);
            }
        }

        avg_time /= REPEATS;
        std::cout << "Avg time async: " << avg_time << " ms\n";
        csv_file << N << "," << avg_time << "\n";
    }
}

int main() {
    std::srand((unsigned)std::time(nullptr));
    std::ofstream csv("data_async.csv");
    csv << "N,avg_time\n";
    run_measurements(csv);
    csv.close();
    return 0;
}
