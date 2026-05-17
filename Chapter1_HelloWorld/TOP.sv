`timescale 1ns / 1ps
`include "uvm_macros.svh"
import uvm_pkg::*;

// ============================================================================
// Interface
// ============================================================================
interface alu_if (input logic clk);
    logic [7:0] x;
    logic [7:0] y;
    logic [1:0] op;
    logic [7:0] result;
    logic       valid;
endinterface

// ============================================================================
// Sequence Item
// ============================================================================
class alu_seq_item extends uvm_sequence_item;
    `uvm_object_utils_begin(alu_seq_item)
        `uvm_field_int(x,      UVM_ALL_ON)
        `uvm_field_int(y,      UVM_ALL_ON)
        `uvm_field_int(op,     UVM_ALL_ON)
        `uvm_field_int(result, UVM_ALL_ON)
    `uvm_object_utils_end

    rand logic [7:0] x;
    rand logic [7:0] y;
    rand logic [1:0] op;
         logic [7:0] result;   // not randomized; filled by monitor or ref model

    constraint op_c { op inside {2'b00, 2'b01}; }

    function new(string name = "alu_seq_item");
        super.new(name);
    endfunction
endclass

// ============================================================================
// Sequencer
// ============================================================================
typedef uvm_sequencer #(alu_seq_item) alu_sequencer;

// ============================================================================
// Sequence
// ============================================================================
class alu_sequence extends uvm_sequence #(alu_seq_item);
    `uvm_object_utils(alu_sequence)

    function new(string name = "alu_sequence");
        super.new(name);
    endfunction

    task body();
        alu_seq_item item;
        repeat (10) begin
            item = alu_seq_item::type_id::create("item");
            start_item(item);
            if (!item.randomize())
                `uvm_fatal("RAND", "Randomization failed")
            finish_item(item);
        end
    endtask
endclass

// ============================================================================
// Driver  -  drives on posedge clk
// ============================================================================
class alu_driver extends uvm_driver #(alu_seq_item);
    `uvm_component_utils(alu_driver)

    virtual alu_if vif;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if (!uvm_config_db #(virtual alu_if)::get(this, "", "vif", vif))
            `uvm_fatal("CFG", "alu_driver: no virtual interface in config_db")
    endfunction

    task run_phase(uvm_phase phase);
        alu_seq_item item;
        vif.x     = 0;
        vif.y     = 0;
        vif.op    = 0;
        vif.valid = 0;
        forever begin
            @(posedge vif.clk);
            vif.valid = 0;
            seq_item_port.get_next_item(item);
            vif.x     = item.x;
            vif.y     = item.y;
            vif.op    = item.op;
            vif.valid = 1;
            seq_item_port.item_done();
        end
    endtask
endclass

// ============================================================================
// Monitor  -  samples on negedge clk (midway through the drive cycle)
//
//  Sends the captured inputs (x, y, op)  → ap_in  → ref model
//  Sends the captured output (result)    → ap_out → scoreboard
// ============================================================================
class alu_monitor extends uvm_monitor;
    `uvm_component_utils(alu_monitor)

    virtual alu_if vif;

    uvm_analysis_port #(alu_seq_item) ap_in;   // to reference model
    uvm_analysis_port #(alu_seq_item) ap_out;  // to scoreboard (actual)

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        ap_in  = new("ap_in",  this);
        ap_out = new("ap_out", this);
        if (!uvm_config_db #(virtual alu_if)::get(this, "", "vif", vif))
            `uvm_fatal("CFG", "alu_monitor: no virtual interface in config_db")
    endfunction

    task run_phase(uvm_phase phase);
        alu_seq_item in_item, out_item;
        forever begin
            @(negedge vif.clk);
            if (vif.valid) begin
                in_item        = alu_seq_item::type_id::create("in_item");
                in_item.x      = vif.x;
                in_item.y      = vif.y;
                in_item.op     = vif.op;
                ap_in.write(in_item);

                out_item        = alu_seq_item::type_id::create("out_item");
                out_item.result = vif.result;
                ap_out.write(out_item);
            end
        end
    endtask
endclass

// ============================================================================
// Reference Model
//
//  Receives inputs from monitor, computes the expected result,
//  and forwards an expected-result transaction to the scoreboard.
// ============================================================================
class alu_ref_model extends uvm_component;
    `uvm_component_utils(alu_ref_model)

    uvm_analysis_imp  #(alu_seq_item, alu_ref_model) analysis_export;
    uvm_analysis_port #(alu_seq_item)                 ap_exp;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        analysis_export = new("analysis_export", this);
        ap_exp          = new("ap_exp",          this);
    endfunction

    // Called by monitor's ap_in whenever new inputs arrive
    function void write(alu_seq_item item);
        alu_seq_item exp_item;
        exp_item    = alu_seq_item::type_id::create("exp_item");
        exp_item.x  = item.x;
        exp_item.y  = item.y;
        exp_item.op = item.op;
        case (item.op)
            2'b00:   exp_item.result = item.x + item.y;
            2'b01:   exp_item.result = item.x - item.y;
            default: exp_item.result = 8'h00;
        endcase
        `uvm_info("REF_MODEL", $sformatf("x=%0d y=%0d op=%0b → expected=%0d",
            item.x, item.y, item.op, exp_item.result), UVM_HIGH)
        ap_exp.write(exp_item);
    endfunction
endclass

// ============================================================================
// Scoreboard
//
//  Receives expected results (from ref model) and actual results (from
//  monitor) via two FIFOs, then compares them in order.
// ============================================================================
class alu_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(alu_scoreboard)

    uvm_tlm_analysis_fifo #(alu_seq_item) exp_fifo;  // expected ← ref model
    uvm_tlm_analysis_fifo #(alu_seq_item) act_fifo;  // actual   ← monitor

    int unsigned pass_count = 0;
    int unsigned fail_count = 0;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        exp_fifo = new("exp_fifo", this);
        act_fifo = new("act_fifo", this);
    endfunction

    // run_phase is intentionally absent - the FIFOs accumulate items automatically
    // via their analysis_export as the monitor and ref model write to them.

    function void check_phase(uvm_phase phase);
        alu_seq_item e, a;
        if (exp_fifo.used() != act_fifo.used())
            `uvm_error("SCB", $sformatf(
                "Transaction count mismatch - expected=%0d actual=%0d",
                exp_fifo.used(), act_fifo.used()))
        while (exp_fifo.used() > 0 && act_fifo.used() > 0) begin
            void'(exp_fifo.try_get(e));
            void'(act_fifo.try_get(a));
            if (e.result !== a.result) begin
                `uvm_error("SCB", $sformatf(
                    "MISMATCH  x=%0d  y=%0d  op=%0b | expected=%0d  actual=%0d",
                    e.x, e.y, e.op, e.result, a.result))
                fail_count++;
            end else begin
                `uvm_info("SCB", $sformatf(
                    "PASS      x=%0d  y=%0d  op=%0b | result=%0d",
                    e.x, e.y, e.op, e.result), UVM_MEDIUM)
                pass_count++;
            end
        end
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("SCB", $sformatf("Results: %0d passed, %0d failed",
            pass_count, fail_count), UVM_NONE)
    endfunction
endclass

// ============================================================================
// Environment  -  instantiates and connects every component
// ============================================================================
class alu_env extends uvm_env;
    `uvm_component_utils(alu_env)

    alu_sequencer  sequencer;
    alu_driver     driver;
    alu_monitor    monitor;
    alu_ref_model  ref_model;
    alu_scoreboard scoreboard;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        sequencer  = alu_sequencer::type_id::create("sequencer",  this);
        driver     = alu_driver::type_id::create    ("driver",     this);
        monitor    = alu_monitor::type_id::create   ("monitor",    this);
        ref_model  = alu_ref_model::type_id::create ("ref_model",  this);
        scoreboard = alu_scoreboard::type_id::create("scoreboard", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        // Driver pulls items from sequencer
        driver.seq_item_port.connect(sequencer.seq_item_export);
        // Monitor → reference model (input transactions)
        monitor.ap_in.connect(ref_model.analysis_export);
        // Monitor → scoreboard (actual output)
        monitor.ap_out.connect(scoreboard.act_fifo.analysis_export);
        // Reference model → scoreboard (expected output)
        ref_model.ap_exp.connect(scoreboard.exp_fifo.analysis_export);
    endfunction
endclass

// ============================================================================
// Test
// ============================================================================
class alu_test extends uvm_test;
    `uvm_component_utils(alu_test)

    alu_env env;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        env = alu_env::type_id::create("env", this);
    endfunction

    task run_phase(uvm_phase phase);
        alu_sequence seq;
        phase.raise_objection(this);
        seq = alu_sequence::type_id::create("seq");
        seq.start(env.sequencer);
        repeat(5) @(posedge env.monitor.vif.clk);
        phase.drop_objection(this);
    endtask
endclass

// ============================================================================
// Top-level module
// ============================================================================
module TOP;
    logic clk;

    // 100 MHz clock
    initial clk = 0;
    always #5 clk = ~clk;

    // Interface instance
    alu_if dut_if (.clk(clk));

    // DUT
    easy_alu dut (
        .x      (dut_if.x),
        .y      (dut_if.y),
        .op     (dut_if.op),
        .result (dut_if.result)
    );

    // Pass interface to every component that needs it, then kick off the test
    initial begin
        uvm_config_db #(virtual alu_if)::set(null, "uvm_test_top.*", "vif", dut_if);
        run_test("alu_test");
    end
endmodule
