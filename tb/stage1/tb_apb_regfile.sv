// tb_apb_regfile.sv  -  Stage 1: self-checking procedural testbench
//
// No classes and no UVM yet. Just tasks, functions, a reference model and
// a checker, which is the skeleton every later stage is built on.
//
// Plusargs:
//   +seed=<n>      random seed (default 1)
//   +num_txn=<n>   number of random transactions (default 500)
//   +waves         dump waves.vcd for GTKWave

`timescale 1ns/1ps

module tb_apb_regfile;

  localparam logic [31:0] ID_VALUE = 32'hA9B0_0001;
  localparam int          NUM_RW   = 7;
  localparam int          MAX_ERR_PRINTS = 10;

  // ---------------------------------------------------------------------------
  // Clock, reset and APB signals
  // ---------------------------------------------------------------------------
  logic        pclk = 1'b0;
  logic        presetn;
  logic        psel, penable, pwrite;
  logic [7:0]  paddr;
  logic [31:0] pwdata, prdata;
  logic        pready, pslverr;

  always #5 pclk = ~pclk;

  apb_regfile #(.ID_VALUE(ID_VALUE)) dut (
    .pclk    (pclk),
    .presetn (presetn),
    .psel    (psel),
    .penable (penable),
    .pwrite  (pwrite),
    .paddr   (paddr),
    .pwdata  (pwdata),
    .prdata  (prdata),
    .pready  (pready),
    .pslverr (pslverr)
  );

  // ---------------------------------------------------------------------------
  // Reference model, scoreboard counters, coverage counters
  // ---------------------------------------------------------------------------
  logic [31:0] model [0:NUM_RW-1];

  int errors  = 0;
  int checks  = 0;
  int seed    = 1;
  int num_txn = 500;

  int cov_wr [0:7];
  int cov_rd [0:7];
  int cov_err_range = 0;
  int cov_err_align = 0;
  int cov_err_ro    = 0;

  // What the spec says PSLVERR should be for this transfer
  function automatic logic exp_slverr(input logic [7:0] addr, input logic is_write);
    return (addr[1:0] != 2'b00) || (addr >= 8'h20) || (is_write && addr[4:2] == 3'd7);
  endfunction

  // What the spec says PRDATA should be for a read of this address
  function automatic logic [31:0] exp_rdata(input logic [7:0] addr);
    if (exp_slverr(addr, 1'b0)) return 32'h0;
    if (addr[4:2] == 3'd7)      return ID_VALUE;
    return model[addr[4:2]];
  endfunction

  function automatic void report_error(input string msg);
    errors++;
    if (errors <= MAX_ERR_PRINTS)
      $display("[%0t] ERROR: %s", $time, msg);
    else if (errors == MAX_ERR_PRINTS + 1)
      $display("[%0t] (further error messages suppressed)", $time);
  endfunction

  function automatic void sample_cov(input logic [7:0] addr, input logic is_write);
    if (addr >= 8'h20)                       cov_err_range++;
    else if (addr[1:0] != 2'b00)             cov_err_align++;
    else if (is_write && addr[4:2] == 3'd7)  cov_err_ro++;
    else if (is_write)                       cov_wr[addr[4:2]]++;
    else                                     cov_rd[addr[4:2]]++;
  endfunction

  // Random helpers. A small xorshift32 generator instead of $random, so a given
  // seed replays the exact same transactions on Icarus and on Verilator.
  // Stage 2 replaces this with rand variables, constraints and randomize().
  logic [31:0] rng_state;

  function automatic void rng_init(input int s);
    rng_state = 32'(s) ^ 32'h9E37_79B9;
    if (rng_state == 0) rng_state = 32'h1;
  endfunction

  function automatic logic [31:0] rand32();
    rng_state = rng_state ^ (rng_state << 13);
    rng_state = rng_state ^ (rng_state >> 17);
    rng_state = rng_state ^ (rng_state << 5);
    return rng_state;
  endfunction

  function automatic int unsigned rnd(input int unsigned range);
    return rand32() % range;
  endfunction

  function automatic logic [7:0] rand_addr();
    int unsigned pick;
    pick = rnd(100);
    if (pick < 80) return {3'b000, 3'(rnd(8)), 2'b00};         // legal, aligned
    if (pick < 90) return 8'h20 + 8'(rnd(8'hE0));               // out of range
    return {3'b000, 3'(rnd(8)), 2'(1 + rnd(3))};                // unaligned
  endfunction

  // ---------------------------------------------------------------------------
  // APB driver tasks: SETUP phase, then ACCESS phase until PREADY
  // ---------------------------------------------------------------------------
  task automatic apb_write(input logic [7:0] addr, input logic [31:0] data, output logic err);
    @(posedge pclk);
    psel    <= 1'b1;
    penable <= 1'b0;
    pwrite  <= 1'b1;
    paddr   <= addr;
    pwdata  <= data;
    @(posedge pclk);
    penable <= 1'b1;
    do @(posedge pclk); while (!pready);
    err      = pslverr;
    psel    <= 1'b0;
    penable <= 1'b0;
  endtask

  task automatic apb_read(input logic [7:0] addr, output logic [31:0] data, output logic err);
    @(posedge pclk);
    psel    <= 1'b1;
    penable <= 1'b0;
    pwrite  <= 1'b0;
    paddr   <= addr;
    @(posedge pclk);
    penable <= 1'b1;
    do @(posedge pclk); while (!pready);
    data     = prdata;
    err      = pslverr;
    psel    <= 1'b0;
    penable <= 1'b0;
  endtask

  // ---------------------------------------------------------------------------
  // Checking wrappers: drive, compare against the model, update the model
  // ---------------------------------------------------------------------------
  task automatic check_write(input logic [7:0] addr, input logic [31:0] data);
    logic err;
    logic exp_err;
    exp_err = exp_slverr(addr, 1'b1);
    apb_write(addr, data, err);
    checks++;
    if (err !== exp_err)
      report_error($sformatf("WRITE addr=0x%02h data=0x%08h  PSLVERR=%0b expected %0b",
                             addr, data, err, exp_err));
    if (!exp_err)
      model[addr[4:2]] = data;
    sample_cov(addr, 1'b1);
  endtask

  task automatic check_read(input logic [7:0] addr);
    logic [31:0] data;
    logic [31:0] exp_data;
    logic        err;
    logic        exp_err;
    exp_err  = exp_slverr(addr, 1'b0);
    exp_data = exp_rdata(addr);
    apb_read(addr, data, err);
    checks++;
    if (err !== exp_err)
      report_error($sformatf("READ  addr=0x%02h  PSLVERR=%0b expected %0b", addr, err, exp_err));
    if (data !== exp_data)
      report_error($sformatf("READ  addr=0x%02h  PRDATA=0x%08h expected 0x%08h",
                             addr, data, exp_data));
    sample_cov(addr, 1'b0);
  endtask

  task automatic do_reset();
    presetn <= 1'b0;
    psel    <= 1'b0;
    penable <= 1'b0;
    pwrite  <= 1'b0;
    paddr   <= '0;
    pwdata  <= '0;
    repeat (3) @(posedge pclk);
    presetn <= 1'b1;
    for (int i = 0; i < NUM_RW; i++)
      model[i] = '0;
    @(posedge pclk);
  endtask

  // ---------------------------------------------------------------------------
  // Protocol monitor: the DUT may only flag an error during an access phase
  // ---------------------------------------------------------------------------
  always @(posedge pclk) begin
    if (presetn === 1'b1 && pslverr === 1'b1 && !(psel && penable))
      report_error("PROTOCOL: PSLVERR asserted outside an access phase");
  end

  // ---------------------------------------------------------------------------
  // Tests
  // ---------------------------------------------------------------------------
  task automatic test_reset_values();
    $display("[%0t] test_reset_values", $time);
    for (int i = 0; i < 8; i++)
      check_read(8'(i * 4));
  endtask

  task automatic test_rw_all_regs();
    $display("[%0t] test_rw_all_regs", $time);
    for (int i = 0; i < NUM_RW; i++)
      check_write(8'(i * 4), 32'h11 * (i + 1));
    for (int i = 0; i < NUM_RW; i++)
      check_read(8'(i * 4));
  endtask

  task automatic test_id_readonly();
    $display("[%0t] test_id_readonly", $time);
    check_write(8'h1C, 32'hFFFF_FFFF);
    check_read(8'h1C);
  endtask

  task automatic test_bad_addresses();
    $display("[%0t] test_bad_addresses", $time);
    check_write(8'h20, 32'hDEAD_BEEF);
    check_read (8'h20);
    check_write(8'hFC, 32'hDEAD_BEEF);
    check_read (8'hFC);
    check_write(8'h01, 32'hDEAD_BEEF);
    check_read (8'h06);
    for (int i = 0; i < NUM_RW; i++)      // nothing above should have landed anywhere
      check_read(8'(i * 4));
  endtask

  task automatic test_reset_midstream();
    $display("[%0t] test_reset_midstream", $time);
    for (int i = 0; i < NUM_RW; i++)
      check_write(8'(i * 4), 32'hCAFE_0000 + i);
    do_reset();
    for (int i = 0; i < 8; i++)
      check_read(8'(i * 4));
  endtask

  task automatic test_random();
    logic [7:0] addr;
    $display("[%0t] test_random (%0d transactions)", $time, num_txn);
    for (int i = 0; i < num_txn; i++) begin
      addr = rand_addr();
      if (rnd(2) == 1)
        check_write(addr, rand32());
      else
        check_read(addr);
    end
    for (int i = 0; i < 8; i++)            // final sweep: model and DUT must agree
      check_read(8'(i * 4));
  endtask

  // ---------------------------------------------------------------------------
  // Report
  // ---------------------------------------------------------------------------
  function automatic void final_report();
    $display("");
    $display("==============================================================");
    $display(" APB REGFILE  |  STAGE 1  |  seed=%0d  random txns=%0d", seed, num_txn);
    $display("==============================================================");
    $display(" Coverage (hits per bin)");
    $display("   reg   addr   hits");
    for (int i = 0; i < 8; i++) begin
      string name;
      name = (i == 7) ? "ID" : "R";
      if (i != 7) name = {name, $sformatf("%0d", i)};
      $display("   %-5s 0x%02h   writes=%0d reads=%0d", name, 8'(i * 4), cov_wr[i], cov_rd[i]);
    end
    $display("   error: out-of-range=%0d  unaligned=%0d  write-to-ID=%0d",
             cov_err_range, cov_err_align, cov_err_ro);
    $display("--------------------------------------------------------------");
    $display(" checks=%0d  errors=%0d", checks, errors);
    if (errors == 0) $display(" TEST PASSED");
    else             $display(" TEST FAILED");
    $display("==============================================================");
  endfunction

  // ---------------------------------------------------------------------------
  // Main
  // ---------------------------------------------------------------------------
  initial begin
    if (!$value$plusargs("seed=%d", seed))       seed    = 1;
    if (!$value$plusargs("num_txn=%d", num_txn)) num_txn = 500;
    rng_init(seed);
    $timeformat(-9, 0, " ns", 0);

    if ($test$plusargs("waves")) begin
      $dumpfile("waves.vcd");
      $dumpvars(0, tb_apb_regfile);
    end

    for (int i = 0; i < 8; i++) begin
      cov_wr[i] = 0;
      cov_rd[i] = 0;
    end

    do_reset();
    test_reset_values();
    test_rw_all_regs();
    test_id_readonly();
    test_bad_addresses();
    test_reset_midstream();
    test_random();

    final_report();
    $finish;
  end

  // Watchdog so a hung handshake can never stall a regression
  initial begin
    #50_000_000;
    report_error("TIMEOUT: simulation did not finish");
    final_report();
    $finish;
  end

endmodule
