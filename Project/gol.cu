#include <cstdint> 
#include <iostream>
#include <vector>
#include <tuple>
#include <chrono>
#include <thread>

using namespace std;

#define length 64
#define width 32

__global__ void useRules(uint8_t *current_doa, uint8_t *neighbours, uint8_t *next_doa) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx >= length * width) return;

    // Pixel per pixel
    uint8_t pixel_neighbour = neighbours[idx];
    if (pixel_neighbour < 2 || pixel_neighbour > 3) {
        next_doa[idx] = false;
    } else if (pixel_neighbour == 3) {
        // Always stay alive if neighours == 3
        next_doa[idx] = true;
    } else {
        // If pixel_neighbour == 2
        next_doa[idx] = current_doa[idx];
    }
}

__global__ void calculateNeighbours(uint8_t *current_doa, uint8_t *neighbours, int *offsets) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx >= length * width) return;

    neighbours[idx] = 0;

    int x = idx % length;
    int y = idx / length;

    for(int i = 0; i < 16; i += 2) {
        int ox = offsets[i];
        int oy = offsets[i + 1];

        int nx = (x + ox + length) % length;
        int ny = (y + oy + width) % width;
        neighbours[idx] += current_doa[nx + ny * length];
    }
}

void setGlider(std::vector<uint8_t>& current_doa){
    current_doa[4 + 4 * length] = 1;
    current_doa[4 + 5 * length] = 1;
    current_doa[4 + 3 * length] = 1;
    current_doa[3 + 5 * length] = 1;
    current_doa[2 + 4 * length] = 1;
}

void generateRandom(std::vector<uint8_t>& current_doa) {
    for (int xy = 0; xy < (length * width); xy++) {
        current_doa[xy] = rand() % 2;
    }
}

std::vector<uint8_t> initialize() {
    std::vector<uint8_t> current_doa(width * length);

    
    generateRandom(current_doa);
    //setGlider(current_doa);

    return current_doa;
}

void print(std::vector<uint8_t> current_doa) {
    // std::cout << "\033[H"; // Clear and move cursor
    std::cout << "\033[2J\033[H";

    for (int xy = 0; xy < (length * width); xy++) {
        std::cout << (current_doa[xy] == 1 ? "x" : " ") << " ";
        
        if ((xy + 1) % length == 0)
            std::cout << "" << std::endl;
    }
    this_thread::sleep_for(chrono::milliseconds(150));

    //this_thread::sleep_for(chrono::milliseconds(1000));
}

int main() {
    std::vector<uint8_t> current_doa = initialize();
    std::vector<uint8_t> next_doa(width * length);
    std::vector<int> offsets;

    for (int i = -1; i <= 1; i++) {
        for (int j = -1; j <= 1; j++) {
            if (i != 0 || j != 0) {
                offsets.push_back(i);
                offsets.push_back(j);
            }
        }
    }

    uint8_t *d_current_doa, *d_next_doa;
    uint8_t *d_neighbours;
    int *d_offsets;

    cudaMalloc((void**)&d_current_doa, length * width * sizeof(uint8_t));
    cudaMalloc((void**)&d_next_doa, length * width * sizeof(uint8_t));
    cudaMalloc((void**)&d_neighbours, length * width * sizeof(uint8_t));
    cudaMalloc((void**)&d_offsets, 16 * sizeof(int));

    cudaMemcpy(d_offsets, offsets.data(), 16 * sizeof(int), cudaMemcpyHostToDevice);

    while (true) {

        cudaMemcpy(d_current_doa, current_doa.data(), length * width * sizeof(uint8_t), cudaMemcpyHostToDevice);

        if ((length * width) <= 1024) {
            calculateNeighbours<<<1, (width * length)>>>(d_current_doa, d_neighbours, d_offsets);
        } else {
            calculateNeighbours<<<(length * width) / 1024 + 1, 1024>>>(d_current_doa, d_neighbours, d_offsets);
        }

        cudaDeviceSynchronize();

        if ((length * width) <= 1024) {
            useRules<<<1, (width * length)>>>(d_current_doa, d_neighbours, d_next_doa);
        } else {
            useRules<<<(length * width) / 1024 + 1, 1024>>>(d_current_doa, d_neighbours, d_next_doa);
        }

        cudaDeviceSynchronize();

        cudaMemcpy(next_doa.data(), d_next_doa, length * width * sizeof(uint8_t), cudaMemcpyDeviceToHost);

        print(current_doa);

        current_doa = next_doa;
    }

    cudaFree(d_current_doa);
    cudaFree(d_next_doa);   
    cudaFree(d_neighbours);

    return 0;
}