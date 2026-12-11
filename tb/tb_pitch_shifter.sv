`timescale 1ns / 1ps

module tb_pitch_shifter;

    localparam int NUM_VECTORS = 320;

    logic              clk;
    logic              rst_n;
    logic              sample_valid;
    logic signed [7:0] audio_in;
    logic        [7:0] pitch_step;
    logic signed [7:0] audio_out;
    logic              out_valid;

    // Instansiasi DUT
    pitch_shifter dut (
        .clk          (clk),
        .rst_n        (rst_n),
        .sample_valid (sample_valid),
        .audio_in     (audio_in),
        .pitch_step   (pitch_step),
        .audio_out    (audio_out),
        .out_valid    (out_valid)
    );

    // Clock 20 MHz (periode 50 ns)
    always #25 clk = ~clk;

    // Memori penyimpan test vector: [23:16]=step, [15:8]=audio_in, [7:0]=expected_out
    logic [23:0] vectors [0:NUM_VECTORS-1];
    logic signed [7:0] expected_out;

    int pass_cnt = 0;
    int fail_cnt = 0;

    // Coverage check untuk 4 state FSM
    logic [3:0] state_visited = 4'b0000;
    always @(posedge clk) begin
        if (rst_n) begin
            state_visited[dut.state] = 1'b1;
        end
    end

    initial begin
        $dumpfile("tb/pitch_shifter.vcd");
        $dumpvars(0, tb_pitch_shifter);

        $readmemh("tb/test_vectors.hex", vectors);

        clk          = 1'b0;
        rst_n        = 1'b0;
        sample_valid = 1'b0;
        audio_in     = 8'sd0;
        pitch_step   = 8'h10;

        repeat (5) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        for (int k = 0; k < NUM_VECTORS; k++) begin
            pitch_step   = vectors[k][23:16];
            audio_in     = $signed(vectors[k][15:8]);
            expected_out = $signed(vectors[k][7:0]);

            // Kirim pulsa sample_valid selama 1 siklus clock
            @(posedge clk);
            sample_valid <= 1'b1;
            @(posedge clk);
            sample_valid <= 1'b0;

            // Tunggu sinyal out_valid dari FSM (S_CAPTURE -> S_INTERP -> S_OUTPUT)
            @(posedge out_valid);
            #1; // Beri jeda delta kecil setelah tepi clock sebelum cek output

            if (audio_out === expected_out) begin
                pass_cnt++;
            end else begin
                fail_cnt++;
                $display("[FAIL] Sampel %0d | Step=0x%02h | In=%0d | Got=%0d | Expected=%0d",
                         k, pitch_step, audio_in, audio_out, expected_out);
            end

            // Jeda antar-sampel (dipercepat 100 siklus agar simulasi & file VCD ringan;
            // tetap memberi waktu penuh untuk memverifikasi transisi S_OUTPUT -> S_IDLE)
            repeat (96) @(posedge clk);
        end

        $display("=============================================");
        $display("SELF-CHECKING TESTBENCH SUMMARY");
        $display("Total Vectors : %0d", NUM_VECTORS);
        $display("PASS          : %0d", pass_cnt);
        $display("FAIL          : %0d", fail_cnt);
        $display("FSM States Hit: %4b (Expected: 1111)", state_visited);
        if (fail_cnt == 0 && state_visited == 4'b1111) begin
            $display("STATUS        : ALL TESTS PASSED");
        end else begin
            $display("STATUS        : TEST FAILED");
        end
        $display("=============================================");

        $finish;
    end

endmodule