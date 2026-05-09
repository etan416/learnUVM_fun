`timescale 1ns / 1ps
`include "uvm_macros.svh"
import uvm_pkg::*;

`uvm_analysis_imp_decl(_c0)
`uvm_analysis_imp_decl(_c1)
`uvm_analysis_imp_decl(_c2)
`uvm_analysis_imp_decl(_c3)

// =============================================================================
// Interface
// =============================================================================
interface alu_if (input logic clk);
    logic [7:0] x;
    logic [7:0] y;
    logic [1:0] op;
    logic [7:0] result;
    logic       valid;
endinterface

// =============================================================================
// Phase 2 — Sequence Item
// op is constrained to add/sub only.  Phase 3 subclass overrides op_c.
// =============================================================================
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
         logic [7:0] result;

    constraint op_c { op inside {2'b00, 2'b01}; }

    function new(string name = "alu_seq_item");
        super.new(name);
    endfunction
endclass

// =============================================================================
// Phase 2 — Sequencer / Sequence
// =============================================================================
typedef uvm_sequencer #(alu_seq_item) alu_sequencer;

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

// =============================================================================
// Phase 2 — Driver / Monitor
// =============================================================================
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

class alu_monitor extends uvm_monitor;
    `uvm_component_utils(alu_monitor)

    virtual alu_if vif;

    uvm_analysis_port #(alu_seq_item) ap_in;
    uvm_analysis_port #(alu_seq_item) ap_out;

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

// =============================================================================
// Phase 2 — Agent
// =============================================================================
class alu_agent extends uvm_agent;
    `uvm_component_utils(alu_agent)

    alu_sequencer       sequencer;
    alu_driver          driver;
    alu_monitor         monitor;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        sequencer = alu_sequencer::type_id::create    ("sequencer",   this);
        driver    = alu_driver::type_id::create       ("driver",      this);
        monitor   = alu_monitor::type_id::create      ("monitor",     this);
    endfunction

    function void connect_phase(uvm_phase phase);
        driver.seq_item_port.connect(sequencer.seq_item_export);
    endfunction
endclass

// =============================================================================
// Phase 2 — Reference Model
// compute is virtual so Phase 3 can override it without touching this class.
// =============================================================================
class alu_ref_model_4core extends uvm_component;
    `uvm_component_utils(alu_ref_model_4core)

    uvm_analysis_imp_c0 #(alu_seq_item, alu_ref_model_4core) export_c0;
    uvm_analysis_imp_c1 #(alu_seq_item, alu_ref_model_4core) export_c1;
    uvm_analysis_imp_c2 #(alu_seq_item, alu_ref_model_4core) export_c2;
    uvm_analysis_imp_c3 #(alu_seq_item, alu_ref_model_4core) export_c3;

    uvm_analysis_port #(alu_seq_item) ap_exp_c0;
    uvm_analysis_port #(alu_seq_item) ap_exp_c1;
    uvm_analysis_port #(alu_seq_item) ap_exp_c2;
    uvm_analysis_port #(alu_seq_item) ap_exp_c3;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        export_c0 = new("export_c0", this);
        export_c1 = new("export_c1", this);
        export_c2 = new("export_c2", this);
        export_c3 = new("export_c3", this);
        ap_exp_c0 = new("ap_exp_c0", this);
        ap_exp_c1 = new("ap_exp_c1", this);
        ap_exp_c2 = new("ap_exp_c2", this);
        ap_exp_c3 = new("ap_exp_c3", this);
    endfunction

    function void write_c0(alu_seq_item item); compute(item, ap_exp_c0); endfunction
    function void write_c1(alu_seq_item item); compute(item, ap_exp_c1); endfunction
    function void write_c2(alu_seq_item item); compute(item, ap_exp_c2); endfunction
    function void write_c3(alu_seq_item item); compute(item, ap_exp_c3); endfunction

    virtual function void compute(alu_seq_item item, uvm_analysis_port #(alu_seq_item) ap);
        alu_seq_item exp_item;
        exp_item        = alu_seq_item::type_id::create("exp_item");
        exp_item.x      = item.x;
        exp_item.y      = item.y;
        exp_item.op     = item.op;
        case (item.op)
            2'b00:   exp_item.result = item.x + item.y;
            2'b01:   exp_item.result = item.x - item.y;
            default: exp_item.result = 8'h00;
        endcase
        ap.write(exp_item);
    endfunction
endclass

// =============================================================================
// Phase 2 — Scoreboard
// =============================================================================
class alu_scoreboard_4core extends uvm_scoreboard;
    `uvm_component_utils(alu_scoreboard_4core)

    uvm_tlm_analysis_fifo #(alu_seq_item) exp_fifo[4];
    uvm_tlm_analysis_fifo #(alu_seq_item) act_fifo[4];

    int unsigned pass_count = 0;
    int unsigned fail_count = 0;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        for (int i = 0; i < 4; i++) begin
            exp_fifo[i] = new($sformatf("exp_fifo_%0d", i), this);
            act_fifo[i] = new($sformatf("act_fifo_%0d", i), this);
        end
    endfunction

    function void check_phase(uvm_phase phase);
        alu_seq_item e, a;
        for (int i = 0; i < 4; i++) begin
            if (exp_fifo[i].used() != act_fifo[i].used())
                `uvm_error("SCB", $sformatf(
                    "core=%0d: transaction count mismatch - expected=%0d actual=%0d",
                    i, exp_fifo[i].used(), act_fifo[i].used()))
            while (exp_fifo[i].used() > 0 && act_fifo[i].used() > 0) begin
                void'(exp_fifo[i].try_get(e));
                void'(act_fifo[i].try_get(a));
                compare(e, a, i);
            end
        end
    endfunction

    function void compare(alu_seq_item e, alu_seq_item a, int ci);
        if (e.result !== a.result) begin
            `uvm_error("SCB", $sformatf(
                "MISMATCH  core=%0d  x=%0d  y=%0d  op=%0b | expected=%0d  actual=%0d",
                ci, e.x, e.y, e.op, e.result, a.result))
            fail_count++;
        end else begin
            `uvm_info("SCB", $sformatf(
                "PASS      core=%0d  x=%0d  y=%0d  op=%0b | result=%0d",
                ci, e.x, e.y, e.op, e.result), UVM_MEDIUM)
            pass_count++;
        end
    endfunction

    function void report_phase(uvm_phase phase);
        `uvm_info("SCB", $sformatf("Results: %0d passed, %0d failed",
            pass_count, fail_count), UVM_NONE)
    endfunction
endclass

// =============================================================================
// Phase 2 — Environment  ← never modified; factory handles everything below
// =============================================================================
class alu_env extends uvm_env;
    `uvm_component_utils(alu_env)

    alu_agent            agent[4];
    alu_ref_model_4core  ref_model;
    alu_scoreboard_4core scoreboard;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        for (int i = 0; i < 4; i++)
            agent[i] = alu_agent::type_id::create($sformatf("agent_%0d", i), this);
        ref_model  = alu_ref_model_4core::type_id::create ("ref_model",  this);
        scoreboard = alu_scoreboard_4core::type_id::create("scoreboard", this);
    endfunction

    function void connect_phase(uvm_phase phase);
        agent[0].monitor.ap_in.connect(ref_model.export_c0);
        agent[1].monitor.ap_in.connect(ref_model.export_c1);
        agent[2].monitor.ap_in.connect(ref_model.export_c2);
        agent[3].monitor.ap_in.connect(ref_model.export_c3);

        agent[0].monitor.ap_out.connect(scoreboard.act_fifo[0].analysis_export);
        agent[1].monitor.ap_out.connect(scoreboard.act_fifo[1].analysis_export);
        agent[2].monitor.ap_out.connect(scoreboard.act_fifo[2].analysis_export);
        agent[3].monitor.ap_out.connect(scoreboard.act_fifo[3].analysis_export);

        ref_model.ap_exp_c0.connect(scoreboard.exp_fifo[0].analysis_export);
        ref_model.ap_exp_c1.connect(scoreboard.exp_fifo[1].analysis_export);
        ref_model.ap_exp_c2.connect(scoreboard.exp_fifo[2].analysis_export);
        ref_model.ap_exp_c3.connect(scoreboard.exp_fifo[3].analysis_export);
    endfunction
endclass

// =============================================================================
// Phase 3 — Sequence Item
// Overrides op_c to allow all four operations.  div-by-zero silently
// returns 8'h00 — glossed over here to keep the factory demo focused.
// =============================================================================
class alu_seq_item_compl extends alu_seq_item;
    `uvm_object_utils(alu_seq_item_compl)

    constraint op_c { op inside {2'b00, 2'b01, 2'b10, 2'b11}; }

    function new(string name = "alu_seq_item_compl");
        super.new(name);
    endfunction
endclass

// =============================================================================
// Phase 3 — Reference Model
// Overrides the virtual compute method to add multiplication and division.
// =============================================================================
class alu_ref_model_4core_compl extends alu_ref_model_4core;
    `uvm_component_utils(alu_ref_model_4core_compl)

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    virtual function void compute(alu_seq_item item, uvm_analysis_port #(alu_seq_item) ap);
        alu_seq_item exp_item;
        exp_item        = alu_seq_item::type_id::create("exp_item");
        exp_item.x      = item.x;
        exp_item.y      = item.y;
        exp_item.op     = item.op;
        case (item.op)
            2'b00:   exp_item.result = item.x + item.y;
            2'b01:   exp_item.result = item.x - item.y;
            2'b10:   exp_item.result = item.x * item.y;
            2'b11:   exp_item.result = (item.y == 8'd0) ? 8'h00 : item.x / item.y;
        endcase
        ap.write(exp_item);
    endfunction
endclass

// =============================================================================
// Test
// Registers factory overrides BEFORE creating the env so every
// type_id::create() inside alu_env picks up the right implementation.
// alu_env is never modified — the factory does all the work.
// =============================================================================
class alu_test extends uvm_test;
    `uvm_component_utils(alu_test)

    alu_env env;

    function new(string name, uvm_component parent);
        super.new(name, parent);
    endfunction

    function void build_phase(uvm_phase phase);
`ifdef COMPLICATED
        alu_seq_item::type_id::set_type_override(alu_seq_item_compl::get_type());
        alu_ref_model_4core::type_id::set_type_override(
            alu_ref_model_4core_compl::get_type());
`endif
        super.build_phase(phase);
        env = alu_env::type_id::create("env", this);
    endfunction

    task run_phase(uvm_phase phase);
        alu_sequence seq0, seq1, seq2, seq3;
        seq0 = alu_sequence::type_id::create("seq0");
        seq1 = alu_sequence::type_id::create("seq1");
        seq2 = alu_sequence::type_id::create("seq2");
        seq3 = alu_sequence::type_id::create("seq3");
        phase.raise_objection(this);
        fork
            seq0.start(env.agent[0].sequencer);
            seq1.start(env.agent[1].sequencer);
            seq2.start(env.agent[2].sequencer);
            seq3.start(env.agent[3].sequencer);
        join
        repeat(5) @(posedge env.agent[0].monitor.vif.clk);
        phase.drop_objection(this);
    endtask
endclass

// =============================================================================
// Top-level module
// `ifdef COMPLICATED selects the DUT.  The UVM factory handles the
// corresponding testbench swap automatically.
// Both DUTs share an identical port list so the wiring below is unchanged.
// =============================================================================
module TOP3;
    logic clk;

    initial clk = 0;
    always #5 clk = ~clk;

    alu_if if0(.clk(clk));
    alu_if if1(.clk(clk));
    alu_if if2(.clk(clk));
    alu_if if3(.clk(clk));

    logic [7:0] x[4], y[4], result[4];
    logic [1:0] op[4];

    assign x[0]  = if0.x;  assign x[1]  = if1.x;  assign x[2]  = if2.x;  assign x[3]  = if3.x;
    assign y[0]  = if0.y;  assign y[1]  = if1.y;  assign y[2]  = if2.y;  assign y[3]  = if3.y;
    assign op[0] = if0.op; assign op[1] = if1.op; assign op[2] = if2.op; assign op[3] = if3.op;

`ifdef COMPLICATED
    complicated_alu_4core dut(.x(x), .y(y), .op(op), .result(result));
`else
    easy_alu_4core        dut(.x(x), .y(y), .op(op), .result(result));
`endif

    assign if0.result = result[0];
    assign if1.result = result[1];
    assign if2.result = result[2];
    assign if3.result = result[3];

    initial begin
        uvm_config_db #(virtual alu_if)::set(null, "uvm_test_top.env.agent_0.*", "vif", if0);
        uvm_config_db #(virtual alu_if)::set(null, "uvm_test_top.env.agent_1.*", "vif", if1);
        uvm_config_db #(virtual alu_if)::set(null, "uvm_test_top.env.agent_2.*", "vif", if2);
        uvm_config_db #(virtual alu_if)::set(null, "uvm_test_top.env.agent_3.*", "vif", if3);
        run_test("alu_test");
    end
endmodule
