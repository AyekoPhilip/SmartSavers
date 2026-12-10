codeunit 50801 "Smart Cash Lifecycle Job"
{
    // Job queue entry point. Parameter String:
    //   LIFECYCLE - default lifecycle (rollover interest, default penalty and blacklist, deposit recovery)
    //   REMINDER  - rollover reminder SMS
    //   LOANOFFER - Smart Cash loan offer SMS to members who qualify and have no running loan
    // Each runs at most once a day (LOANOFFER at most once per interval); a run already done
    // (e.g. by a catch-up) is skipped.
    TableNo = "Job Queue Entry";

    trigger OnRun()
    var
        Scheduler: Codeunit "Smart Cash Lifecycle Scheduler";
    begin
        Scheduler.ExecuteJob(Rec."Parameter String");
    end;
}
