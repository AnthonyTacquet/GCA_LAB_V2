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
#include <curand.h>
#include <curand_kernel.h>

#include <SDL2/SDL.h>
#include <SDL2/SDL_timer.h>

using namespace std;

#define M 960       // VR width
#define N 1280       // VR height
#define C 3         // Colors
#define OFFSET 16   // Header length

#define length 1080
#define width 1920

#define window_x 1920
#define window_y 1080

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

__global__ void calculateNeighbours(u_int32_t *current_doa, u_int32_t *neighbours, int *offsets, curandState *states) {
    int idx = threadIdx.x + blockIdx.x * blockDim.x;
    if (idx >= length * width) return;


    int x = idx % length;
    int y = idx / length;

    u_int32_t avg_R = 0;
    u_int32_t avg_G = 0;
    u_int32_t avg_B = 0;

    //u_int32_t var_R = (color_variation[0] & MASK_R) >> 24;
    //u_int32_t var_G = (color_variation[0] & MASK_G) >> 16;
    //u_int32_t var_B = (color_variation[0] & MASK_B) >> 8;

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
        curandState localState = states[idx];

        int var_R = (curand(&localState) % 41 - 20);
        int var_G = (curand(&localState) % 41 - 20);
        int var_B = (curand(&localState) % 41 - 20);

        int val_R = (avg_R / count) + var_R;
        int val_G = (avg_G / count) + var_G;
        int val_B = (avg_B / count) + var_B;

        states[idx] = localState; // save back state

        neighbours[idx] = ((val_R < 255 && val_R > 50 ? val_R : val_R < 50 ? 60 : 235) << 24)
                        | ((val_G < 255 && val_G > 50 ? val_G : val_G < 50 ? 60 : 235) << 16)
                        | ((val_B < 255 && val_B > 50 ? val_B : val_B < 50 ? 60 : 235) << 8)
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

void get_image_array(uint8_t *image_array) {
    FILE *imageFile = fopen("./anna.ppm", "rb");
    if (!imageFile)
    {
        perror("ERROR: Cannot open image file");
        exit(EXIT_FAILURE);
    }

    size_t expected_size = M * N * C + OFFSET;
    size_t read_size = fread(image_array, sizeof(uint8_t), expected_size, imageFile);

    if (read_size != expected_size)
    {
        fprintf(stderr, "ERROR: Unexpected image size (read %zu bytes)\n", read_size);
        fclose(imageFile);
        exit(EXIT_FAILURE);
    }

    fclose(imageFile);
}

std::vector<u_int32_t> load_image() {
    std::vector<u_int32_t> current_doa(width * length, 0);

    uint8_t* image_array = (uint8_t*)malloc(M * N * C + OFFSET);
    if (!image_array)
    {
        fprintf(stderr, "ERROR: malloc failed\n");
        exit(EXIT_FAILURE);
    }

    get_image_array(image_array);

    int offset_x = (width - M) / 2;
    int offset_y = (length - N) / 2;

    for (int y = 0; y < N; y++)
    {
        for (int x = 0; x < M; x++)
        {
            int gx = x + offset_x;
            int gy = y + offset_y;

            if (gx < 0 || gx >= width || gy < 0 || gy >= length)
                continue;

            int img_idx = OFFSET + (y * M + x) * C;
            int grid_idx = gx + gy * width;

            uint8_t r = image_array[img_idx + 0];
            uint8_t g = image_array[img_idx + 1];
            uint8_t b = image_array[img_idx + 2];

            current_doa[grid_idx] =
                ((u_int32_t)r << 24) |
                ((u_int32_t)g << 16) |
                ((u_int32_t)b << 8);
        }
    }

    free(image_array);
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
    curandState *d_states;

    int total = length * width;

    cudaMalloc(&d_states, total * sizeof(curandState));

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

    int threads = (width * length);
    int blocks = 1;

    if ((length * width) > 1024) {
        threads = 1024;
        blocks = (length * width) / 1024 + 1;
    }

    init_rng<<<blocks, threads>>>(d_states, 1234UL);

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
                } else if (event.key.keysym.scancode == SDL_SCANCODE_H) {
                    current_doa = load_image();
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

        float cell_x = window_x / (float)width;
        float cell_y = window_y / (float)length;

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
                calculateNeighbours<<<1, (width * length)>>>(d_current_doa, d_neighbours, d_offsets, d_states);
            } else {
                calculateNeighbours<<<(length * width) / 1024 + 1, 1024>>>(d_current_doa, d_neighbours, d_offsets, d_states);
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
    cudaFree(d_states);

    return 0;
}