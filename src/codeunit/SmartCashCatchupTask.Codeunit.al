codeunit 50802 "Smart Cash Catch-up Task"
{
    // Background task started by a login or by opening the Smart Cash Loans list when today's run is missing.
    // Runs whatever is due; errors are recorded on Smart Cash Lifecycle Setup.

    trigger OnRun()
    var
        Scheduler: Codeunit "Smart Cash Lifecycle Scheduler";
    begin
        Scheduler.RunCatchUp();
    end;
}
