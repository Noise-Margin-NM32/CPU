#define MEM_SIZE 256

volatile int mem[MEM_SIZE];

typedef struct {
    int re;
    int im;
} Complex;

/* ========================================================================= */
/* 4-Point Complex FFT (Radix-2 Cooley-Tukey / DFT Analytical Formulation)   */
/* Forward Transform: X[k] = sum_{n=0..3} x[n] * W_4^{kn}, where W_4 = -j   */
/* ========================================================================= */
void fft4(const Complex *in, Complex *out) {
    // k = 0: X[0] = x[0] + x[1] + x[2] + x[3]
    out[0].re = in[0].re + in[1].re + in[2].re + in[3].re;
    out[0].im = in[0].im + in[1].im + in[2].im + in[3].im;

    // k = 1: X[1] = x[0] - j*x[1] - x[2] + j*x[3] = (x[0] - x[2]) + j*(x[3] - x[1])
    out[1].re = (in[0].re - in[2].re) + (in[1].im - in[3].im);
    out[1].im = (in[0].im - in[2].im) - (in[1].re - in[3].re);

    // k = 2: X[2] = x[0] - x[1] + x[2] - x[3]
    out[2].re = (in[0].re - in[1].re) + (in[2].re - in[3].re);
    out[2].im = (in[0].im - in[1].im) + (in[2].im - in[3].im);

    // k = 3: X[3] = x[0] + j*x[1] - x[2] - j*x[3] = (x[0] - x[2]) + j*(x[1] - x[3])
    out[3].re = (in[0].re - in[2].re) - (in[1].im - in[3].im);
    out[3].im = (in[0].im - in[2].im) + (in[1].re - in[3].re);
}

/* ========================================================================= */
/* 4-Point Complex IFFT                                                      */
/* Inverse Transform: x[n] = (1/4) * sum_{k=0..3} X[k] * W_4^{-kn}           */
/* ========================================================================= */
void ifft4(const Complex *in, Complex *out) {
    // n = 0: x[0] = (1/4) * (X[0] + X[1] + X[2] + X[3])
    out[0].re = (in[0].re + in[1].re + in[2].re + in[3].re) / 4;
    out[0].im = (in[0].im + in[1].im + in[2].im + in[3].im) / 4;

    // n = 1: x[1] = (1/4) * (X[0] + j*X[1] - X[2] - j*X[3])
    out[1].re = ((in[0].re - in[2].re) - (in[1].im - in[3].im)) / 4;
    out[1].im = ((in[0].im - in[2].im) + (in[1].re - in[3].re)) / 4;

    // n = 2: x[2] = (1/4) * (X[0] - X[1] + X[2] - X[3])
    out[2].re = ((in[0].re - in[1].re) + (in[2].re - in[3].re)) / 4;
    out[2].im = ((in[0].im - in[1].im) + (in[2].im - in[3].im)) / 4;

    // n = 3: x[3] = (1/4) * (X[0] - j*X[1] - X[2] + j*X[3])
    out[3].re = ((in[0].re - in[2].re) + (in[1].im - in[3].im)) / 4;
    out[3].im = ((in[0].im - in[2].im) - (in[1].re - in[3].re)) / 4;
}

int main(void) {
    // Initialize input sequence x = [1, 2, 3, 4]
    Complex seq[4];
    seq[0].re = 1; seq[0].im = 0;
    seq[1].re = 2; seq[1].im = 0;
    seq[2].re = 3; seq[2].im = 0;
    seq[3].re = 4; seq[3].im = 0;

    Complex X[4];
    Complex recon[4];

    // 1. Forward FFT
    fft4(seq, X);

    // Write Fourier domain results to mem[0..7]
    mem[0] = X[0].re; mem[1] = X[0].im; // Expected: 10,  0
    mem[2] = X[1].re; mem[3] = X[1].im; // Expected: -2,  2
    mem[4] = X[2].re; mem[5] = X[2].im; // Expected: -2,  0
    mem[6] = X[3].re; mem[7] = X[3].im; // Expected: -2, -2

    // 2. Inverse FFT
    ifft4(X, recon);

    // Write Reconstructed time-domain results to mem[8..15]
    mem[8]  = recon[0].re; mem[9]  = recon[0].im; // Expected: 1, 0
    mem[10] = recon[1].re; mem[11] = recon[1].im; // Expected: 2, 0
    mem[12] = recon[2].re; mem[13] = recon[2].im; // Expected: 3, 0
    mem[14] = recon[3].re; mem[15] = recon[3].im; // Expected: 4, 0

    // Exact mathematical verification
    int pass = 1;
    if (X[0].re != 10 || X[0].im != 0)  pass = 0;
    if (X[1].re != -2 || X[1].im != 2)  pass = 0;
    if (X[2].re != -2 || X[2].im != 0)  pass = 0;
    if (X[3].re != -2 || X[3].im != -2) pass = 0;

    if (recon[0].re != 1 || recon[0].im != 0) pass = 0;
    if (recon[1].re != 2 || recon[1].im != 0) pass = 0;
    if (recon[2].re != 3 || recon[2].im != 0) pass = 0;
    if (recon[3].re != 4 || recon[3].im != 0) pass = 0;

    mem[16] = pass; // 1 if FFT & IFFT pass

    // Write completion marker at mem[64]
    mem[64] = 0xABCD1234;

    while (1) {
        // Spin halt
    }
    return 0;
}
