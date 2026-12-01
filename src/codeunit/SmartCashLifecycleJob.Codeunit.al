codeunit 50801 "Smart Cash Lifecycle Job"
{
    // Job queue entry point. Parameter String:
    //   LIFECYCLE - default lifecycle (rollover interest, default penalty and blacklist, deposit recovery)
    //   REMINDER  - rollover reminder SMS
    // Each runs at most once a day; a run already done today (e.g. by a catch-up) is skipped.
    TableNo = "Job Queue Entry";

    trigger OnRun()
    var
        Scheduler: Codeunit "Smart Cash Lifecycle Scheduler";
    begin
        Scheduler.ExecuteJob(Rec."Parameter String");
    end;
}
