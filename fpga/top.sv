module top (
    input  logic       CLOCK_50,
    input  logic [3:0] KEY,
    input  logic [9:0] SW,
    output logic [9:0] LEDR,
    output logic [6:0] HEX0,
    output logic [6:0] HEX1,
    output logic [6:0] HEX2,
    output logic [6:0] HEX3,
    output logic [6:0] HEX4,
    output logic [6:0] HEX5
);

    logic rst_n;
    assign rst_n = KEY[0]; // Active-low: tekan KEY[0] untuk reset

    // Matikan 7-segment yang tidak dipakai (active-low)
    assign HEX2 = 7'b1111111;
    assign HEX3 = 7'b1111111;
    assign HEX4 = 7'b1111111;
    assign HEX5 = 7'b1111111;

    // =========================================================================
    // 1. Pembangkit Pulsa Sampling (Mode DESim vs Mode Hardware 2 kHz)
    // =========================================================================
    logic [21:0] clk_cnt;
    logic [21:0] clk_limit;
    logic        sample_tick;

    // SW[3]=1: Mode Visual DESim (SW[4]=0 -> 200 siklus, SW[4]=1 -> 2000 siklus)
    // SW[3]=0: Mode Hardware 2 kHz pada clock 50 MHz (25.000 siklus)
    always_comb begin
        if (SW[3]) begin
            clk_limit = SW[4] ? 22'd2_000 : 22'd200;
        end else begin
            clk_limit = 22'd24_999;
        end
    end

    always_ff @(posedge CLOCK_50 or negedge rst_n) begin
        if (!rst_n) begin
            clk_cnt     <= 22'd0;
            sample_tick <= 1'b0;
        end else if (clk_cnt >= clk_limit) begin
            clk_cnt     <= 22'd0;
            sample_tick <= 1'b1;
        end else begin
            clk_cnt     <= clk_cnt + 22'd1;
            sample_tick <= 1'b0;
        end
    end

    // =========================================================================
    // 2. Generator Sinyal Sinus Internal (24 Titik per Gelombang)
    // =========================================================================
    logic [4:0]        lut_idx;
    logic signed [7:0] sine_sample;

    always_ff @(posedge CLOCK_50 or negedge rst_n) begin
        if (!rst_n) begin
            lut_idx <= 5'd0;
        end else if (sample_tick) begin
            if (lut_idx == 5'd23) lut_idx <= 5'd0;
            else                  lut_idx <= lut_idx + 5'd1;
        end
    end

    always_comb begin
        case (lut_idx)
            5'd0:  sine_sample =  8'sd0;    5'd1:  sine_sample =  8'sd26;
            5'd2:  sine_sample =  8'sd50;   5'd3:  sine_sample =  8'sd71;
            5'd4:  sine_sample =  8'sd87;   5'd5:  sine_sample =  8'sd97;
            5'd6:  sine_sample =  8'sd100;  5'd7:  sine_sample =  8'sd97;
            5'd8:  sine_sample =  8'sd87;   5'd9:  sine_sample =  8'sd71;
            5'd10: sine_sample =  8'sd50;   5'd11: sine_sample =  8'sd26;
            5'd12: sine_sample =  8'sd0;    5'd13: sine_sample = -8'sd26;
            5'd14: sine_sample = -8'sd50;   5'd15: sine_sample = -8'sd71;
            5'd16: sine_sample = -8'sd87;   5'd17: sine_sample = -8'sd97;
            5'd18: sine_sample = -8'sd100;  5'd19: sine_sample = -8'sd97;
            5'd20: sine_sample = -8'sd87;   5'd21: sine_sample = -8'sd71;
            5'd22: sine_sample = -8'sd50;   5'd23: sine_sample = -8'sd26;
            default: sine_sample = 8'sd0;
        endcase
    end

    // =========================================================================
    // 3. Pemilih Rasio Pitch (SW[2:0]) & Tampilan 7-Segment
    // =========================================================================
    logic [7:0] pitch_step;

    localparam logic [6:0] SEG_0 = 7'b1000000;
    localparam logic [6:0] SEG_1 = 7'b1111001;
    localparam logic [6:0] SEG_2 = 7'b0100100;
    localparam logic [6:0] SEG_5 = 7'b0010010;
    localparam logic [6:0] SEG_7 = 7'b1111000;

    always_comb begin
        case (SW[2:0])
            3'd0: begin pitch_step = 8'h10; HEX1 = SEG_1; HEX0 = SEG_0; end // 1.0x
            3'd1: begin pitch_step = 8'h20; HEX1 = SEG_2; HEX0 = SEG_0; end // 2.0x
            3'd2: begin pitch_step = 8'h08; HEX1 = SEG_0; HEX0 = SEG_5; end // 0.5x
            3'd3: begin pitch_step = 8'h18; HEX1 = SEG_1; HEX0 = SEG_5; end // 1.5x
            3'd4: begin pitch_step = 8'h0C; HEX1 = SEG_0; HEX0 = SEG_7; end // 0.75x
            default: begin pitch_step = 8'h10; HEX1 = SEG_1; HEX0 = SEG_0; end
        endcase
    end

    // =========================================================================
    // 4. Instansiasi Portable Core (UNCHANGED dari src/pitch_shifter.sv)
    // =========================================================================
    logic signed [7:0] audio_out;
    logic              out_valid;

    pitch_shifter u_core (
        .clk          (CLOCK_50),
        .rst_n        (rst_n),
        .sample_valid (sample_tick),
        .audio_in     (sine_sample),
        .pitch_step   (pitch_step),
        .audio_out    (audio_out),
        .out_valid    (out_valid)
    );

    // =========================================================================
    // 5. Visualisasi Gelombang di LEDR[9:0]
    // =========================================================================
    logic signed [8:0] wave_offset;
    assign wave_offset = $signed({audio_out[7], audio_out}) + 9'sd100;

    // LEDR[8] = ritme gelombang input, LEDR[9] = ritme gelombang output
    assign LEDR[8] = ~sine_sample[7];
    assign LEDR[9] = ~audio_out[7];

    // LEDR[7:0] = bar-graph naik-turun amplitudo gelombang output
    always_comb begin
        if      (wave_offset >= 9'sd175) LEDR[7:0] = 8'b1111_1111;
        else if (wave_offset >= 9'sd150) LEDR[7:0] = 8'b0111_1111;
        else if (wave_offset >= 9'sd125) LEDR[7:0] = 8'b0011_1111;
        else if (wave_offset >= 9'sd100) LEDR[7:0] = 8'b0001_1111;
        else if (wave_offset >= 9'sd75)  LEDR[7:0] = 8'b0000_1111;
        else if (wave_offset >= 9'sd50)  LEDR[7:0] = 8'b0000_0111;
        else if (wave_offset >= 9'sd25)  LEDR[7:0] = 8'b0000_0011;
        else                             LEDR[7:0] = 8'b0000_0001;
    end

endmodule