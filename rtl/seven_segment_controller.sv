`timescale 1ns / 1ps

module seven_segment_controller #(
    parameter int unsigned DIGIT_CYCLES = 100_000,
    parameter int unsigned PAGE_CYCLES  = 200_000_000
) (
    input  logic        clk,
    input  logic        rst,
    input  logic [31:0] result_data,
    input  logic        capture_result,
    input  logic        clear_display,
    output logic [6:0]  seg,
    output logic [7:0]  an,
    output logic        dp
);
    localparam int SCAN_W = (DIGIT_CYCLES <= 1) ? 1 : $clog2(DIGIT_CYCLES);
    localparam int PAGE_W = (PAGE_CYCLES <= 1) ? 1 : $clog2(PAGE_CYCLES);
    localparam logic [3:0] SYMBOL_H=4'ha, SYMBOL_BLANK=4'hf;
    logic [31:0] result_reg, binary_shift;
    logic [39:0] bcd_work, bcd_shifted, bcd_digits;
    logic [38:0] bcd_adjusted;
    logic [5:0] bit_count;
    logic converting, display_valid, has_upper, page_high;
    logic [PAGE_W-1:0] page_count;
    logic [SCAN_W-1:0] scan_count;
    logic [2:0] scan_index;
    logic [31:0] symbols;
    logic seen_nonzero;
    logic [6:0] segments_reg;
    logic [7:0] anodes_reg;

    always_comb begin
        bcd_adjusted = bcd_work[38:0];
        for (int digit=0; digit<9; digit++) begin
            if (bcd_work[digit*4 +: 4] >= 4'd5)
                bcd_adjusted[digit*4 +: 4] = bcd_work[digit*4 +: 4] + 4'd3;
        end

        if (bcd_work[39:36] >= 4'd5)
            bcd_adjusted[38:36] = bcd_work[38:36] + 3'd3;
        bcd_shifted = {bcd_adjusted, binary_shift[31]};
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            result_reg <= 32'd0;
            binary_shift <= 32'd0;
            bcd_work <= 40'd0;
            bcd_digits <= 40'd0;
            bit_count <= 6'd0;
            converting <= 1'b0;
            display_valid <= 1'b0;
            has_upper <= 1'b0;
            page_high <= 1'b0;
            page_count <= '0;
        end else if (clear_display) begin
            result_reg <= 32'd0;
            binary_shift <= 32'd0;
            bcd_work <= 40'd0;
            bcd_digits <= 40'd0;
            bit_count <= 6'd0;
            converting <= 1'b0;
            display_valid <= 1'b0;
            has_upper <= 1'b0;
            page_high <= 1'b0;
            page_count <= '0;
        end else if (capture_result) begin
            result_reg <= result_data;
            binary_shift <= result_data;
            bcd_work <= 40'd0;
            bit_count <= 6'd0;
            converting <= 1'b1;
            page_high <= 1'b0;
            page_count <= '0;
        end else if (converting) begin
            bcd_work <= bcd_shifted;
            binary_shift <= {binary_shift[30:0], 1'b0};
            if (bit_count == 6'd31) begin
                bcd_digits <= bcd_shifted;
                display_valid <= 1'b1;
                has_upper <= (result_reg > 32'd99_999_999);
                converting <= 1'b0;
                bit_count <= 6'd0;
                page_high <= 1'b0;
                page_count <= '0;
            end else bit_count <= bit_count + 6'd1;
        end else if (display_valid && has_upper) begin
            if (page_count == PAGE_W'(PAGE_CYCLES-1)) begin
                page_count <= '0;
                page_high <= ~page_high;
            end else page_count <= page_count + 1'b1;
        end else begin
            page_count <= '0;
            page_high <= 1'b0;
        end
    end

    always_comb begin
        symbols = {8{SYMBOL_BLANK}};
        seen_nonzero = 1'b0;
        if (display_valid) begin
            if (has_upper && page_high) begin
                symbols[31:28] = SYMBOL_H;
                symbols[3:0] = bcd_digits[35:32];
                if (bcd_digits[39:36] != 4'd0) symbols[7:4] = bcd_digits[39:36];
            end else begin
                for (int digit=7; digit>=0; digit--) begin
                    if (bcd_digits[digit*4 +: 4] != 4'd0) seen_nonzero = 1'b1;
                    if (has_upper || seen_nonzero || digit==0)
                        symbols[digit*4 +: 4] = bcd_digits[digit*4 +: 4];
                end
            end
        end
    end

    function automatic logic [6:0] decode(input logic [3:0] symbol);

        case (symbol)
            4'd0: decode=7'b1000000;
            4'd1: decode=7'b1111001;
            4'd2: decode=7'b0100100;
            4'd3: decode=7'b0110000;
            4'd4: decode=7'b0011001;
            4'd5: decode=7'b0010010;
            4'd6: decode=7'b0000010;
            4'd7: decode=7'b1111000;
            4'd8: decode=7'b0000000;
            4'd9: decode=7'b0010000;
            SYMBOL_H: decode=7'b0001001;
            default: decode=7'b1111111;
        endcase
    endfunction

    always_ff @(posedge clk) begin
        if (rst) begin
            scan_count <= '0;
            scan_index <= 3'd0;
            segments_reg <= 7'h7f;
            anodes_reg <= 8'hff;
        end else begin
            if (scan_count == SCAN_W'(DIGIT_CYCLES-1)) begin
                scan_count <= '0;
                scan_index <= scan_index + 3'd1;
                anodes_reg <= 8'hff;
            end else begin
                scan_count <= scan_count + 1'b1;
                if (scan_count == 0) begin
                    anodes_reg <= 8'hff;
                    segments_reg <= decode(symbols[scan_index*4 +: 4]);
                end else if (scan_count == 1) begin
                    if (display_valid && segments_reg != 7'h7f)
                        anodes_reg <= ~(8'b00000001 << scan_index);
                    else anodes_reg <= 8'hff;
                end
            end

            if (clear_display || !display_valid) begin
                segments_reg <= 7'h7f;
                anodes_reg <= 8'hff;
            end
        end
    end

    assign an  = (rst || clear_display || !display_valid) ? 8'hff : anodes_reg;
    assign seg = (rst || clear_display || !display_valid) ? 7'h7f : segments_reg;
    assign dp  = 1'b1;

`ifndef SYNTHESIS
    initial begin
        if (DIGIT_CYCLES < 3) $fatal(1,"DIGIT_CYCLES debe ser >=3.");
        if (PAGE_CYCLES < 1) $fatal(1,"PAGE_CYCLES debe ser >=1.");
    end
`endif
endmodule
