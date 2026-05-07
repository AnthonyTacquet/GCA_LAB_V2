#ifdef __CUDACC__
#define _IMMINTRIN_H_INCLUDED
#define _X86INTRIN_H_INCLUDED
#endif

#include <cstdint> 
#include <iostream>
#include <vector>
#include <tuple>
#include <chrono>
#include <thread>
#include <curand.h>
#include <curand_kernel.h>

using namespace std;

#define ITERATIONS 1000

#define length 5000
#define width 5000

#define MASK_R 0xff000000
#define MASK_G 0x00ff0000
#define MASK_B 0x0000ff00
#define MASK_N 0x000000ff

__global__ void init_rng(curandState *states, unsigned long seed) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    curand_init(seed, idx, 0, &states[idx]);
}

__global__ void useRules(u_int32_t *current_doa, u_int32_t *neighbours, u_int32_t *next_doa) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx >= length * width) return;

    // Pixel per pixel
    u_int32_t pixel_neighbour = neighbours[idx] & MASK_N;

    if (pixel_neighbour < 2 || pixel_neighbour > 3) {
        next_doa[idx] = 0;
    } else if (pixel_neighbour == 3) {
        // Always stay alive if neighours == 3
        next_doa[idx] = neighbours[idx];
    } else {
        // If pixel_neighbour == 2
        next_doa[idx] = current_doa[idx];
    }
}

__global__ void calculateNeighbours(
    u_int32_t *current_doa,
    u_int32_t *neighbours,
    int *offsets,
    curandState *states
) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;

    if (idx >= (length * width))
        return;

    int x = idx % width;
    int y = idx / width;

    u_int32_t avg_R = 0;
    u_int32_t avg_G = 0;
    u_int32_t avg_B = 0;

    u_int32_t count = 0;

    // Check 8 neighbours
    for (int i = 0; i < 16; i += 2) {

        int ox = offsets[i];
        int oy = offsets[i + 1];

        // Faster wraparound than modulo
        int nx = x + ox;
        int ny = y + oy;

        if (nx < 0)
            nx += width;
        else if (nx >= width)
            nx -= width;

        if (ny < 0)
            ny += length;
        else if (ny >= length)
            ny -= length;

        // Read global memory ONCE
        u_int32_t neighbor = current_doa[nx + ny * width];

        if (neighbor > 0) {

            count++;

            avg_R += (neighbor & MASK_R) >> 24;
            avg_G += (neighbor & MASK_G) >> 16;
            avg_B += (neighbor & MASK_B) >> 8;
        }
    }

    // Dead cell
    if (count == 0) {
        neighbours[idx] = 0;
        return;
    }

    // Local RNG state
    curandState localState = states[idx];

    int var_R = (curand(&localState) % 41) - 20;
    int var_G = (curand(&localState) % 41) - 20;
    int var_B = (curand(&localState) % 41) - 20;

    states[idx] = localState;

    int val_R = (avg_R / count) + var_R;
    int val_G = (avg_G / count) + var_G;
    int val_B = (avg_B / count) + var_B;

    // Clamp colors
    val_R = (val_R < 50) ? 60 : ((val_R > 255) ? 235 : val_R);
    val_G = (val_G < 50) ? 60 : ((val_G > 255) ? 235 : val_G);
    val_B = (val_B < 50) ? 60 : ((val_B > 255) ? 235 : val_B);

    // Pack RGB + neighbour count
    neighbours[idx] =
        ((u_int32_t)val_R << 24) |
        ((u_int32_t)val_G << 16) |
        ((u_int32_t)val_B << 8)  |
        count;
}

// Bright green glider: R=0, G=255, B=0
#define DEFAULT_COLOR ((u_int32_t)((0 << 24) | (255 << 16) | (0 << 8)))

void generateRandom(std::vector<u_int32_t>& current_doa) {
    for (int xy = 0; xy < (length * width); xy++) {
        u_int32_t r=rand()%256, g=rand()%256, b=rand()%256;

        if(!r&&!g&&!b) 
            r=255; 
            
        current_doa[xy] = (rand()%2)==1 ? ((r<<24)|(g<<16)|(b<<8)) : 0;
    }
}

std::vector<u_int32_t> initialize() {
    std::vector<u_int32_t> current_doa(width * length);

    return current_doa;
}


std::vector<u_int32_t> random_pattern() {
    std::vector<u_int32_t> current_doa(width * length);

    generateRandom(current_doa);

    return current_doa;
}

void print_progress(int current, int end, double time_ms) {
    int percent = (current * 100) / end;

    // Return cursor to start of line
    std::cout << "\r";

    std::cout << "Progress [";

    const int barWidth = 50;

    int filled = (percent * barWidth) / 100;

    for (int i = 0; i < barWidth; i++) {
        if (i < filled)
            std::cout << "#";
        else
            std::cout << " ";
    }

    std::cout << "] ";

    std::cout << percent << "%";
    std::cout << " | time: " << (time_ms / 1000.0f) << "s";
    std::cout << " | iter: " << current << "/" << end;
    std::cout << " | matrix: " << length << "x"s << width;
    // Force terminal update
    std::cout << std::flush;
}

int main() {
    std::vector<u_int32_t> current_doa = random_pattern();
    std::vector<u_int32_t> next_doa(width * length);
    std::vector<int> offsets;

    for (int i = -1; i <= 1; i++) {
        for (int j = -1; j <= 1; j++) {
            if (i != 0 || j != 0) {
                offsets.push_back(i);
                offsets.push_back(j);
            }
        }
    }

    u_int32_t *d_current_doa, *d_next_doa;
    u_int32_t *d_neighbours;
    int *d_offsets;
    curandState *d_states;

    int total = length * width;

    cudaMalloc(&d_states, total * sizeof(curandState));

    cudaMalloc((void**)&d_current_doa, length * width * sizeof(u_int32_t));
    cudaMalloc((void**)&d_next_doa, length * width * sizeof(u_int32_t));
    cudaMalloc((void**)&d_neighbours, length * width * sizeof(u_int32_t));
    cudaMalloc((void**)&d_offsets, 16 * sizeof(int));

    int threads = (width * length);
    int blocks = 1;

    if ((length * width) > 1024) {
        threads = 1024;
        blocks = (length * width + 1023) / 1024;
    }

    init_rng<<<blocks, threads>>>(d_states, 1234UL);

    cudaMemcpy(d_offsets, offsets.data(), 16 * sizeof(int), cudaMemcpyHostToDevice);
    cudaMemcpy(d_current_doa, current_doa.data(), length * width * sizeof(u_int32_t), cudaMemcpyHostToDevice);

    cudaEvent_t start, middle, stop;
    cudaEventCreate(&start);
    cudaEventCreate(&stop);
    cudaEventCreate(&middle);

    cudaEventRecord(start);

    print_progress(0, ITERATIONS, 0);

    for (int i = 0; i < ITERATIONS; i++) {
        cudaMemset(d_neighbours, 0, length * width * sizeof(u_int32_t));

        if ((length * width) <= 1024) {
            calculateNeighbours<<<1, (width * length)>>>(d_current_doa, d_neighbours, d_offsets, d_states);
        } else {
            calculateNeighbours<<<blocks, 1024>>>(d_current_doa, d_neighbours, d_offsets, d_states);
        }

        if ((length * width) <= 1024) {
            useRules<<<1, (width * length)>>>(d_current_doa, d_neighbours, d_next_doa);
        } else {
            useRules<<<blocks, 1024>>>(d_current_doa, d_neighbours, d_next_doa);
        }

        std::swap(d_current_doa, d_next_doa);// current_doa = next_doa;

        // Measure intermediate
        if (i % 50 == 0) {
            cudaEventRecord(middle);
            cudaEventSynchronize(middle);

            float ms = 0;
            cudaEventElapsedTime(&ms, start, middle);

            print_progress(i, ITERATIONS, ms);
        }
    }

    cudaEventRecord(stop);
    cudaEventSynchronize(stop);

    float ms = 0;
    cudaEventElapsedTime(&ms, start, stop);

    print_progress(ITERATIONS, ITERATIONS, ms);

    std::cout << "\nFINISHED" << std::endl;
    std::cout << "TOTAL TIME: " << (ms / 1000.0f) << "s" << std::endl;

    cudaMemcpy(next_doa.data(), d_next_doa, length * width * sizeof(u_int32_t), cudaMemcpyDeviceToHost);

    cudaFree(d_current_doa);
    cudaFree(d_next_doa);   
    cudaFree(d_neighbours);
    cudaFree(d_offsets);
    cudaFree(d_states);

    return 0;
}