`timescale 1ns / 1ps

module complicated_alu (
    input  logic [7:0] x,
    input  logic [7:0] y,
    input  logic [1:0] op,
    output logic [7:0] result
);
    always_comb begin
        case (op)
            2'b00:   result = x + y;
            2'b01:   result = x - y;
            2'b10:   result = x * y;
            2'b11:   result = (y == 8'd0) ? 8'h00 : x / y;
        endcase
    end
endmodule
