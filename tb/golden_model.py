import math

FS = 2000.0  # Frekuensi sampling 2 kHz

def to_hex8(val):
    return f"{val & 0xFF:02X}"

def generate_vectors(filename="tb/test_vectors.hex"):
    buf = [0] * 32
    wr_ptr = 0
    rd_ptr_fp = 0

    # Daftar skenario uji: (nama, frekuensi_Hz, pitch_step_Q4_4, jumlah_sampel)
    scenarios = [
        ("Normal 1.0x (E2 82.41 Hz)",   82.41,  0x10, 64),
        ("Octave Up 2.0x (E2 82.41 Hz)",82.41,  0x20, 64),
        ("Sub-Oct 0.5x (E2 82.41 Hz)",  82.41,  0x08, 64),
        ("Fifth 1.5x (E2 82.41 Hz)",    82.41,  0x18, 64),
        ("Drop 0.75x (E4 329.63 Hz)",   329.63, 0x0C, 64),
    ]

    lines = []
    sample_idx = 0

    for name, freq, step, count in scenarios:
        for _ in range(count):
            # Generate gelombang sinus 8-bit signed (-100 s/d +100)
            audio_in = int(round(100.0 * math.sin(2.0 * math.pi * freq * sample_idx / FS)))
            sample_idx += 1

            # Simulasi bit-accurate sesuai arsitektur hardware
            idx0 = (rd_ptr_fp >> 4) & 0x1F
            idx1 = (idx0 + 1) & 0x1F
            frac = rd_ptr_fp & 0x0F

            s0 = buf[idx0]
            s1 = buf[idx1]

            # Update buffer & write pointer
            buf[wr_ptr] = audio_in
            wr_ptr = (wr_ptr + 1) & 0x1F

            # Interpolasi linear bit-exact (arithmetic shift right)
            expected_out = s0 + (((s1 - s0) * frac) >> 4)

            # Update read pointer (9-bit wrap-around)
            rd_ptr_fp = (rd_ptr_fp + step) & 0x1FF

            # Format per baris: PP_II_OO (pitch_step, audio_in, expected_out)
            lines.append(f"{to_hex8(step)}{to_hex8(audio_in)}{to_hex8(expected_out)}")

    with open(filename, "w") as f:
        for line in lines:
            f.write(line + "\n")

    print(f"Berhasil membuat {len(lines)} test vectors di {filename}")

if __name__ == "__main__":
    generate_vectors()