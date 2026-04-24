#ifdef __CUDACC__
#define _IMMINTRIN_H_INCLUDED
#define _X86INTRIN_H_INCLUDED
#endif

// nvcc gol.cu -o gol_gpu -lSDL2 -Xcompiler -march=native

#include <cstdint> 
#include <iostream>
#include <vector>
#include <tuple>
#include <chrono>
#include <thread>

#include <SDL2/SDL.h>
#include <SDL2/SDL_timer.h>

using namespace std;

#define length 512
#define width 512

#define window_x 1024
#define window_y 1024

#define MASK_R 0xff000000
#define MASK_G 0x00ff0000
#define MASK_B 0x0000ff00
#define MASK_N 0x000000ff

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

__global__ void calculateNeighbours(u_int32_t *current_doa, u_int32_t *neighbours, int *offsets) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx >= length * width) return;


    int x = idx % length;
    int y = idx / length;

    u_int32_t avg_R = 0;
    u_int32_t avg_G = 0;
    u_int32_t avg_B = 0;

    for(int i = 0; i < 16; i += 2) {
        int ox = offsets[i];
        int oy = offsets[i + 1];

        int nx = (x + ox + length) % length;
        int ny = (y + oy + width) % width;

        if (current_doa[nx + ny * length] > 0) { 
            neighbours[idx] += 1;
            avg_R += (current_doa[nx + ny * length] & MASK_R) >> 24;
            avg_G += (current_doa[nx + ny * length] & MASK_G) >> 16;
            avg_B += (current_doa[nx + ny * length] & MASK_B) >> 8;
        }
    }

    u_int32_t count = neighbours[idx]; // save before overwrite
    if (count > 0) {
        neighbours[idx] = ((avg_R / count) << 24)
                        | ((avg_G / count) << 16)
                        | ((avg_B / count) << 8)
                        | count; // preserve count in low byte for useRules
    } else {
        neighbours[idx] = 0;
    }
}

// Bright green glider: R=0, G=255, B=0
#define DEFAULT_COLOR ((u_int32_t)((0 << 24) | (255 << 16) | (0 << 8)))

void setGlider(std::vector<u_int32_t>& current_doa){
    current_doa[4 + 4 * length] = DEFAULT_COLOR;
    current_doa[4 + 5 * length] = DEFAULT_COLOR;
    current_doa[4 + 3 * length] = DEFAULT_COLOR;
    current_doa[3 + 5 * length] = DEFAULT_COLOR;
    current_doa[2 + 4 * length] = DEFAULT_COLOR;
}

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

int main() {
    std::vector<u_int32_t> current_doa = initialize();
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

    cudaMalloc((void**)&d_current_doa, length * width * sizeof(u_int32_t));
    cudaMalloc((void**)&d_next_doa, length * width * sizeof(u_int32_t));
    cudaMalloc((void**)&d_neighbours, length * width * sizeof(u_int32_t));
    cudaMalloc((void**)&d_offsets, 16 * sizeof(int));

    cudaMemcpy(d_offsets, offsets.data(), 16 * sizeof(int), cudaMemcpyHostToDevice);

    if (SDL_Init(SDL_INIT_VIDEO) != 0) {
        printf("error initializing SDL: %s\n", SDL_GetError());
        return 1;
    }

    SDL_Window* win = SDL_CreateWindow("GAME",
                                       SDL_WINDOWPOS_CENTERED,
                                       SDL_WINDOWPOS_CENTERED,
                                       window_x, window_y,
                                       SDL_WINDOW_SHOWN);

    SDL_Renderer* renderer = SDL_CreateRenderer(win, -1, SDL_RENDERER_ACCELERATED);

    bool running = true;
    bool pause = false;
    SDL_Event event;

    while (running) {
        while (SDL_PollEvent(&event)) {
            if (event.type == SDL_QUIT) {
                running = false;
            } else if (event.type == SDL_MOUSEBUTTONDOWN) {
                float mouseX = event.button.x;
                float mouseY = event.button.y;

                int x = (int) ((width / (float) window_x) * mouseX);
                int y = (int) ((length / (float) window_y) * mouseY);

                //std::cout << x << ":" << y << std::endl;
                //std::cout << mouseX << ":" << mouseY << std::endl;

                //setGlider(current_doa);
                int i = x + y * length;

                if (event.button.button == SDL_BUTTON_LEFT) {
                    current_doa[i] = DEFAULT_COLOR;
                } else if (event.button.button == SDL_BUTTON_RIGHT) {
                    current_doa[i] = 0;
                }
            } else if (event.type == SDL_KEYDOWN) {
                if (event.key.keysym.scancode == SDL_SCANCODE_SPACE) {
                    pause = !pause;
                }
                else if (event.key.keysym.scancode == SDL_SCANCODE_C) {
                    current_doa = initialize();
                }
                else if (event.key.keysym.scancode == SDL_SCANCODE_R) {
                    current_doa = random_pattern();
                }
            } else if (event.type == SDL_MOUSEMOTION) {
                float mouseX = event.motion.x;
                float mouseY = event.motion.y;

                int x = (int) ((width / (float) window_x) * mouseX);
                int y = (int) ((length / (float) window_y) * mouseY);

                int i = x + y * length;

                if (event.motion.state & SDL_BUTTON_LMASK) {
                    current_doa[i] = DEFAULT_COLOR;
                } else if (event.motion.state & SDL_BUTTON_RMASK) {
                    current_doa[i] = 0;
                }
            }
        }

        SDL_SetRenderDrawColor(renderer, 0, 0, 0, 255);

        SDL_RenderClear(renderer);

        int cell_x = window_x / width;
        int cell_y = window_y / length;

        for (int x = 0; x < width; x++) {
            for (int y = 0; y < length; y++) {
                if (current_doa[x + y * length]) {
                    u_int32_t pixel = current_doa[x + y * length];

                    u_int8_t R = (current_doa[x + y * length] & MASK_R) >> 24;
                    u_int8_t G = (current_doa[x + y * length] & MASK_G) >> 16;
                    u_int8_t B = (current_doa[x + y * length] & MASK_B) >> 8;

                    SDL_SetRenderDrawColor(renderer, R, G, B, 255);

                    SDL_Rect rectangle;
                    rectangle.w = cell_x;
                    rectangle.h = cell_y;
                    rectangle.x = x * cell_x;
                    rectangle.y = y * cell_y;
                    SDL_RenderFillRect(renderer, &rectangle);
                }
            }
        }


        SDL_RenderPresent(renderer);

        if (!pause) {

            cudaMemcpy(d_current_doa, current_doa.data(), length * width * sizeof(u_int32_t), cudaMemcpyHostToDevice);
            // Bug fix: clear neighbour buffer each frame to prevent accumulation
            cudaMemset(d_neighbours, 0, length * width * sizeof(u_int32_t));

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

            cudaMemcpy(next_doa.data(), d_next_doa, length * width * sizeof(u_int32_t), cudaMemcpyDeviceToHost);

            //print(current_doa);

            current_doa = next_doa;
        }
    }

    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(win);
    SDL_Quit();


    cudaFree(d_current_doa);
    cudaFree(d_next_doa);   
    cudaFree(d_neighbours);
    cudaFree(d_offsets); // Bug fix: was never freed

    return 0;
}