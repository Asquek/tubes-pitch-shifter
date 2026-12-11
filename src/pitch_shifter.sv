module pitch_shifter (
    input  logic              clk,
    input  logic              rst_n,
    input  logic              sample_valid,
    input  logic signed [7:0] audio_in,
    input  logic        [7:0] pitch_step,
    output logic signed [7:0] audio_out,
    output logic              out_valid
);

    // =========================================================================
    // 1. CONTROL PATH (4-State Enum FSM)
    // =========================================================================
    typedef enum logic [1:0] {
        S_IDLE    = 2'd0,
        S_CAPTURE = 2'd1,
        S_INTERP  = 2'd2,
        S_OUTPUT  = 2'd3
    } state_t;

    state_t state, next_state;

    // Sinyal kontrol dari FSM ke Datapath
    logic en_latch_in;
    logic en_capture;
    logic en_interp;
    logic en_output;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= S_IDLE;
        end else begin
            state <= next_state;
        end
    end

    always_comb begin
        next_state  = state;
        en_latch_in = 1'b0;
        en_capture  = 1'b0;
        en_interp   = 1'b0;
        en_output   = 1'b0;

        case (state)
            S_IDLE: begin
                if (sample_valid) begin
                    en_latch_in = 1'b1;
                    next_state  = S_CAPTURE;
                end
            end

            S_CAPTURE: begin
                en_capture = 1'b1;
                next_state = S_INTERP;
            end

            S_INTERP: begin
                en_interp  = 1'b1;
                next_state = S_OUTPUT;
            end

            S_OUTPUT: begin
                en_output  = 1'b1;
                next_state = S_IDLE;
            end

            default: begin
                next_state = S_IDLE;
            end
        endcase
    end

    // =========================================================================
    // 2. DATAPATH (Circular Buffer 32x8-bit & Linear Interpolation)
    // =========================================================================
    logic signed [7:0] buffer [0:31];
    logic        [4:0] wr_ptr;
    logic        [8:0] rd_ptr_fp; // [8:4] = integer index (0..31), [3:0] = frac

    logic signed [7:0] in_sample_reg;
    logic        [7:0] step_reg;
    logic signed [7:0] s0_reg;
    logic signed [7:0] s1_reg;
    logic        [3:0] frac_reg;
    logic signed [7:0] result_reg;

    logic        [4:0] idx0;
    logic        [4:0] idx1;
    logic signed [8:0] diff;
    logic signed [12:0] prod;
    logic signed [8:0] interp_sum;

    // Logika kombinasional alamat baca & aritmatika interpolasi linear
    always_comb begin
        idx0       = rd_ptr_fp[8:4];
        idx1       = rd_ptr_fp[8:4] + 5'd1;
        diff       = $signed({s1_reg[7], s1_reg}) - $signed({s0_reg[7], s0_reg});
        prod       = $signed({{4{diff[8]}}, diff}) * $signed({9'd0, frac_reg});
        interp_sum = $signed({s0_reg[7], s0_reg}) + $signed(prod[12:4]);
    end

    integer i;
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr        <= 5'd0;
            rd_ptr_fp     <= 9'd0;
            in_sample_reg <= 8'sd0;
            step_reg      <= 8'd0;
            s0_reg        <= 8'sd0;
            s1_reg        <= 8'sd0;
            frac_reg      <= 4'd0;
            result_reg    <= 8'sd0;
            audio_out     <= 8'sd0;
            out_valid     <= 1'b0;
            for (i = 0; i < 32; i = i + 1) begin
                buffer[i] <= 8'sd0;
            end
        end else begin
            // Default out_valid turun setelah 1 siklus
            out_valid <= 1'b0;

            if (en_latch_in) begin
                in_sample_reg <= audio_in;
                step_reg      <= pitch_step;
            end

            if (en_capture) begin
                buffer[wr_ptr] <= in_sample_reg;
                wr_ptr         <= wr_ptr + 5'd1;
                s0_reg         <= buffer[idx0];
                s1_reg         <= buffer[idx1];
                frac_reg       <= rd_ptr_fp[3:0];
            end

            if (en_interp) begin
                result_reg <= $signed(interp_sum[7:0]);
            end

            if (en_output) begin
                audio_out <= result_reg;
                out_valid <= 1'b1;
                rd_ptr_fp <= rd_ptr_fp + {1'b0, step_reg};
            end
        end
    end

endmodule