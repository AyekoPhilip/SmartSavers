codeunit 50800 "Smart Cash Lifecycle Scheduler"
{
    // Runs the Smart Cash lifecycle and rollover reminders once a day, and the loan offer SMS every
    // "Loan Offer Interval (Days)" days, from the job queue or as a catch-up.
    //
    // * Job queue: three recurring daily entries (lifecycle, reminders, loan offers) run codeunit
    //   "Smart Cash Lifecycle Job". The loan offer entry runs daily but only sends when the interval is up.
    //   They run as the user who set them to Ready, so create them while signed in as the service account.
    // * Catch-up: a staff login or opening the Smart Cash Loans list starts a background task when today's
    //   run is missing. It never runs while the user waits, never shows an error, and never re-arms the
    //   job queue entries (that would make them run as the staff member).
    // * Each job runs at most once a day (loan offers at most once per interval), and never twice at
    //   the same time ("... Running Since" marker).
    //
    // Codeunit.Run(Codeunit::"Smart Cash Lifecycle Scheduler", IntegerRec) starts a catch-up with
    // IntegerRec.Number = the trigger (CatchUpFromLogin / CatchUpFromListOpen). Callers ignore the result.
    TableNo = Integer;

    trigger OnRun()
    begin
        StartCatchUp(Rec.Number);
    end;

    var
        JobLifecycleTok: Label 'LIFECYCLE', Locked = true;
        JobReminderTok: Label 'REMINDER', Locked = true;
        JobRunLifecycleTok: Label 'RUN-LIFECYCLE', Locked = true;
        JobRunReminderTok: Label 'RUN-REMINDER', Locked = true;
        JobLoanOfferTok: Label 'LOANOFFER', Locked = true;
        JobRunLoanOfferTok: Label 'RUN-LOANOFFER', Locked = true;
        JobCategoryTok: Label 'SMARTCASH', Locked = true;
        JobCategoryDescTxt: Label 'Smart Cash lifecycle';
        LifecycleJobDescTxt: Label 'Smart Cash default lifecycle (rollover, penalty, recovery)';
        ReminderJobDescTxt: Label 'Smart Cash rollover reminder SMS';
        LoanOfferJobDescTxt: Label 'Smart Cash loan offer SMS';
        LoginTriggerTxt: Label 'Login';
        ListOpenTriggerTxt: Label 'Smart Cash list opened';
        ManualTriggerTxt: Label 'Manual';
        NoTemplateUserErr: Label 'Enter the Posting Template User ID on the Smart Cash Lifecycle Setup page before the lifecycle can run unattended.';
        UnknownJobErr: Label 'Unknown Smart Cash job parameter "%1". Use LIFECYCLE, REMINDER or LOANOFFER.', Comment = '%1 = parameter string';
        StaleRunMinutes: Integer;

    procedure CatchUpFromLogin(): Integer
    begin
        exit(1);
    end;

    procedure CatchUpFromListOpen(): Integer
    begin
        exit(2);
    end;

    procedure JobParameterLifecycle(): Text[250]
    begin
        exit(JobLifecycleTok);
    end;

    procedure JobParameterReminder(): Text[250]
    begin
        exit(JobReminderTok);
    end;

    procedure JobParameterLoanOffer(): Text[250]
    begin
        exit(JobLoanOfferTok);
    end;

    #region Catch-up trigger

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"System Initialization", 'OnAfterLogin', '', false, false)]
    local procedure CatchUpOnLogin()
    var
        TriggerRec: Record Integer;
    begin
        // Only interactive sessions; job queue and web service sessions also "log in".
        if not GuiAllowed() then
            exit;
        // Codeunit.Run with a result is not allowed inside a write transaction (another login
        // subscriber may have opened one); skip rather than risk an error at login.
        if Database.IsInWriteTransaction() then
            exit;
        TriggerRec.Number := CatchUpFromLogin();
        // Codeunit.Run with a result: any error is swallowed so a login is never blocked.
        if not Codeunit.Run(Codeunit::"Smart Cash Lifecycle Scheduler", TriggerRec) then
            ClearLastError();
    end;

    /// <summary>
    /// Starts a background catch-up when today's run is missing. Cheap when nothing is due:
    /// one uncommitted read, no lock.
    /// </summary>
    local procedure StartCatchUp(Source: Integer)
    var
        Setup: Record "Smart Cash Lifecycle Setup";
        TriggerTxt: Text[30];
    begin
        if not GuiAllowed() then
            exit;
        Setup.ReadIsolation(IsolationLevel::ReadUncommitted);
        if not Setup.Get() then
            exit;
        case Source of
            CatchUpFromLogin():
                begin
                    if not Setup."Catch-up on Login" then
                        exit;
                    TriggerTxt := LoginTriggerTxt;
                end;
            CatchUpFromListOpen():
                begin
                    if not Setup."Catch-up on List Open" then
                        exit;
                    TriggerTxt := ListOpenTriggerTxt;
                end;
            else
                exit;
        end;
        if not IsAnythingDue(Setup) or CatchUpStartedRecently(Setup) then
            exit;
        if not TaskScheduler.CanCreateTask() then
            exit;

        // Re-check under a lock so simultaneous logins start one task between them.
        Setup.ReadIsolation(IsolationLevel::UpdLock);
        Setup.Get();
        if not IsAnythingDue(Setup) or CatchUpStartedRecently(Setup) then
            exit;
        Setup."Last Catch-up Started At" := CurrentDateTime();
        Setup."Last Catch-up Started By" := CopyStr(UserId(), 1, MaxStrLen(Setup."Last Catch-up Started By"));
        Setup."Last Catch-up Trigger" := TriggerTxt;
        Setup.Modify();
        TaskScheduler.CreateTask(Codeunit::"Smart Cash Catch-up Task", Codeunit::"Smart Cash Catch-up Failure", true, CompanyName(), CurrentDateTime());
    end;

    local procedure IsAnythingDue(Setup: Record "Smart Cash Lifecycle Setup"): Boolean
    begin
        exit(IsLifecycleDue(Setup, true) or IsReminderDue(Setup, true) or IsLoanOfferDue(Setup, true));
    end;

    local procedure CatchUpStartedRecently(Setup: Record "Smart Cash Lifecycle Setup"): Boolean
    var
        RetryMinutes: Integer;
    begin
        if Setup."Last Catch-up Started At" = 0DT then
            exit(false);
        RetryMinutes := Setup."Catch-up Retry Minutes";
        if RetryMinutes <= 0 then
            RetryMinutes := 60;
        exit(CurrentDateTime() - Setup."Last Catch-up Started At" < RetryMinutes * 60000);
    end;

    #endregion

    #region Running the jobs

    /// <summary>
    /// Background catch-up: runs whatever is due now. Errors are recorded on the setup, not raised.
    /// </summary>
    procedure RunCatchUp(): Boolean
    var
        LifecycleError: Text;
        ReminderError: Text;
        LoanOfferError: Text;
        LifecycleOk: Boolean;
        ReminderOk: Boolean;
        LoanOfferOk: Boolean;
    begin
        LifecycleOk := RunLifecycle(true, LifecycleError);
        ReminderOk := RunReminders(true, ReminderError);
        LoanOfferOk := RunLoanOffers(true, LoanOfferError);
        if LifecycleOk and ReminderOk and LoanOfferOk then
            exit(true);
        if LifecycleError <> '' then
            RecordCatchUpError(LifecycleError)
        else
            if ReminderError <> '' then
                RecordCatchUpError(ReminderError)
            else
                RecordCatchUpError(LoanOfferError);
        exit(false);
    end;

    /// <summary>
    /// Runs the lifecycle report once for today. Returns true when it ran, or had nothing to do
    /// (already ran today, running elsewhere, or before the start time when RespectStartTime).
    /// </summary>
    procedure RunLifecycle(RespectStartTime: Boolean; var ErrorText: Text): Boolean
    var
        Setup: Record "Smart Cash Lifecycle Setup";
        TempJobQueueEntry: Record "Job Queue Entry" temporary;
        Success: Boolean;
    begin
        ErrorText := '';
        Setup.LockTable();
        if not Setup.Get() then
            exit(true);
        if not IsLifecycleDue(Setup, RespectStartTime) then
            exit(true);
        if Setup."Posting Template User ID" = '' then begin
            ErrorText := NoTemplateUserErr;
            exit(false);
        end;
        Setup."Lifecycle Running Since" := CurrentDateTime();
        Setup.Modify();
        Commit();

        // Run the report in its own transaction so a failure still clears the running marker.
        ClearLastError();
        TempJobQueueEntry."Parameter String" := JobRunLifecycleTok;
        Success := Codeunit.Run(Codeunit::"Smart Cash Lifecycle Job", TempJobQueueEntry);
        if not Success then
            ErrorText := GetLastErrorText();

        Setup.LockTable();
        Setup.Get();
        Setup."Lifecycle Running Since" := 0DT;
        if Success then begin
            Setup."Last Lifecycle Run Date" := Today();
            Setup."Last Lifecycle Run At" := CurrentDateTime();
            Setup."Last Lifecycle Run By" := CopyStr(UserId(), 1, MaxStrLen(Setup."Last Lifecycle Run By"));
        end;
        Setup.Modify();
        Commit();
        exit(Success);
    end;

    /// <summary>
    /// Sends today's rollover reminders once. Same return rules as RunLifecycle.
    /// </summary>
    procedure RunReminders(RespectStartTime: Boolean; var ErrorText: Text): Boolean
    var
        Setup: Record "Smart Cash Lifecycle Setup";
        TempJobQueueEntry: Record "Job Queue Entry" temporary;
        Success: Boolean;
    begin
        ErrorText := '';
        Setup.LockTable();
        if not Setup.Get() then
            exit(true);
        if not IsReminderDue(Setup, RespectStartTime) then
            exit(true);
        Setup."Reminder Running Since" := CurrentDateTime();
        Setup.Modify();
        Commit();

        ClearLastError();
        TempJobQueueEntry."Parameter String" := JobRunReminderTok;
        Success := Codeunit.Run(Codeunit::"Smart Cash Lifecycle Job", TempJobQueueEntry);
        if not Success then
            ErrorText := GetLastErrorText();

        Setup.LockTable();
        Setup.Get();
        Setup."Reminder Running Since" := 0DT;
        if Success then begin
            Setup."Last Reminder Run Date" := Today();
            Setup."Last Reminder Run At" := CurrentDateTime();
            Setup."Last Reminder Run By" := CopyStr(UserId(), 1, MaxStrLen(Setup."Last Reminder Run By"));
        end;
        Setup.Modify();
        Commit();
        exit(Success);
    end;

    /// <summary>
    /// Sends the loan offer SMS when the interval since the last run is up. Same return rules as RunLifecycle.
    /// </summary>
    procedure RunLoanOffers(RespectStartTime: Boolean; var ErrorText: Text): Boolean
    var
        Setup: Record "Smart Cash Lifecycle Setup";
        TempJobQueueEntry: Record "Job Queue Entry" temporary;
        Success: Boolean;
    begin
        ErrorText := '';
        Setup.LockTable();
        if not Setup.Get() then
            exit(true);
        if not IsLoanOfferDue(Setup, RespectStartTime) then
            exit(true);
        Setup."Loan Offer Running Since" := CurrentDateTime();
        Setup.Modify();
        Commit();

        ClearLastError();
        TempJobQueueEntry."Parameter String" := JobRunLoanOfferTok;
        Success := Codeunit.Run(Codeunit::"Smart Cash Lifecycle Job", TempJobQueueEntry);
        if not Success then
            ErrorText := GetLastErrorText();

        Setup.LockTable();
        Setup.Get();
        Setup."Loan Offer Running Since" := 0DT;
        if Success then begin
            Setup."Last Loan Offer Run Date" := Today();
            Setup."Last Loan Offer Run At" := CurrentDateTime();
            Setup."Last Loan Offer Run By" := CopyStr(UserId(), 1, MaxStrLen(Setup."Last Loan Offer Run By"));
        end;
        Setup.Modify();
        Commit();
        exit(Success);
    end;

    /// <summary>
    /// Called by "Smart Cash Lifecycle Job" inside its own transaction. Not for direct use.
    /// </summary>
    internal procedure ExecuteJob(JobParameter: Text)
    var
        Setup: Record "Smart Cash Lifecycle Setup";
        LifecycleReport: Report "Loan Default Lifecycle";
        ReminderReport: Report "Smart Cash Rollover Reminder";
        LoanOfferReport: Report "Smart Cash Loan Offer SMS";
        ErrorText: Text;
    begin
        case UpperCase(JobParameter) of
            JobLifecycleTok:
                if not RunLifecycle(false, ErrorText) then
                    Error(ErrorText);
            JobReminderTok:
                if not RunReminders(false, ErrorText) then
                    Error(ErrorText);
            JobLoanOfferTok:
                if not RunLoanOffers(false, ErrorText) then
                    Error(ErrorText);
            JobRunLifecycleTok:
                begin
                    Setup.Get();
                    LifecycleReport.SetScheduledRun(Setup."Posting Template User ID", Setup."Default Penalty %", Setup."Post Lifecycle Journal");
                    LifecycleReport.UseRequestPage(false);
                    LifecycleReport.Run();
                end;
            JobRunReminderTok:
                begin
                    ReminderReport.UseRequestPage(false);
                    ReminderReport.Run();
                end;
            JobRunLoanOfferTok:
                begin
                    LoanOfferReport.UseRequestPage(false);
                    LoanOfferReport.Run();
                end;
            else
                Error(UnknownJobErr, JobParameter);
        end;
    end;

    procedure IsLifecycleDue(Setup: Record "Smart Cash Lifecycle Setup"; RespectStartTime: Boolean): Boolean
    begin
        if Setup."Last Lifecycle Run Date" >= Today() then
            exit(false);
        if IsRunning(Setup."Lifecycle Running Since") then
            exit(false);
        if RespectStartTime and (Time() < Setup."Lifecycle Start Time") then
            exit(false);
        exit(true);
    end;

    procedure IsReminderDue(Setup: Record "Smart Cash Lifecycle Setup"; RespectStartTime: Boolean): Boolean
    begin
        if Setup."Last Reminder Run Date" >= Today() then
            exit(false);
        if IsRunning(Setup."Reminder Running Since") then
            exit(false);
        if RespectStartTime and (Time() < Setup."Reminder Start Time") then
            exit(false);
        exit(true);
    end;

    procedure IsLoanOfferDue(Setup: Record "Smart Cash Lifecycle Setup"; RespectStartTime: Boolean): Boolean
    begin
        if not Setup."Send Loan Offer SMS" then
            exit(false);
        if Setup."Last Loan Offer Run Date" >= Today() then
            exit(false);
        if (Setup."Last Loan Offer Run Date" <> 0D) and (Setup."Loan Offer Interval (Days)" > 0) then
            if Today() < Setup."Last Loan Offer Run Date" + Setup."Loan Offer Interval (Days)" then
                exit(false);
        if IsRunning(Setup."Loan Offer Running Since") then
            exit(false);
        if RespectStartTime and (Time() < Setup."Loan Offer Start Time") then
            exit(false);
        exit(true);
    end;

    /// <summary>
    /// The day the next loan offer run is due; 0D when loan offers are switched off.
    /// </summary>
    procedure NextLoanOfferDate(Setup: Record "Smart Cash Lifecycle Setup"): Date
    begin
        if not Setup."Send Loan Offer SMS" then
            exit(0D);
        if Setup."Last Loan Offer Run Date" = 0D then
            exit(Today());
        if Setup."Last Loan Offer Run Date" + Setup."Loan Offer Interval (Days)" < Today() then
            exit(Today());
        exit(Setup."Last Loan Offer Run Date" + Setup."Loan Offer Interval (Days)");
    end;

    local procedure IsRunning(RunningSince: DateTime): Boolean
    begin
        // A marker older than this is a run that died without clearing it.
        if StaleRunMinutes = 0 then
            StaleRunMinutes := 180;
        if RunningSince = 0DT then
            exit(false);
        exit(CurrentDateTime() - RunningSince < StaleRunMinutes * 60000);
    end;

    internal procedure RecordCatchUpError(ErrorText: Text)
    var
        Setup: Record "Smart Cash Lifecycle Setup";
    begin
        Setup.LockTable();
        if not Setup.Get() then
            exit;
        Setup."Last Catch-up Error" := CopyStr(ErrorText, 1, MaxStrLen(Setup."Last Catch-up Error"));
        Setup."Last Catch-up Error At" := CurrentDateTime();
        Setup.Modify();
    end;

    /// <summary>
    /// "Run Missed Jobs Now" on the setup page: runs whatever is still due today, ignoring the start times.
    /// </summary>
    procedure RunMissedJobsNow(var ResultText: Text)
    var
        Setup: Record "Smart Cash Lifecycle Setup";
        LifecycleError: Text;
        ReminderError: Text;
        LoanOfferError: Text;
    begin
        Setup.GetSetup();
        Setup."Last Catch-up Started At" := CurrentDateTime();
        Setup."Last Catch-up Started By" := CopyStr(UserId(), 1, MaxStrLen(Setup."Last Catch-up Started By"));
        Setup."Last Catch-up Trigger" := ManualTriggerTxt;
        Setup.Modify();
        Commit();
        RunLifecycle(false, LifecycleError);
        RunReminders(false, ReminderError);
        RunLoanOffers(false, LoanOfferError);
        if LifecycleError <> '' then
            ResultText := LifecycleError
        else
            if ReminderError <> '' then
                ResultText := ReminderError
            else
                ResultText := LoanOfferError;
        if ResultText <> '' then begin
            RecordCatchUpError(ResultText);
            Commit();
        end;
    end;

    #endregion

    #region Job queue entries

    /// <summary>
    /// Creates (or updates) the daily job queue entries and sets them to Ready.
    /// They will run as the current user.
    /// </summary>
    procedure CreateOrUpdateJobQueueEntries()
    var
        Setup: Record "Smart Cash Lifecycle Setup";
    begin
        Setup.GetSetup();
        if Setup."Posting Template User ID" = '' then
            Error(NoTemplateUserErr);
        EnsureJobQueueCategory();
        Setup."Lifecycle Job Queue Entry ID" :=
            CreateOrUpdateJobQueueEntry(Setup."Lifecycle Job Queue Entry ID", JobLifecycleTok, LifecycleJobDescTxt, Setup."Lifecycle Start Time");
        Setup."Reminder Job Queue Entry ID" :=
            CreateOrUpdateJobQueueEntry(Setup."Reminder Job Queue Entry ID", JobReminderTok, ReminderJobDescTxt, Setup."Reminder Start Time");
        if Setup."Send Loan Offer SMS" then begin
            if Setup.InitLoanOfferDefaults() then;
            Setup."Loan Offer Job Queue Entry ID" :=
                CreateOrUpdateJobQueueEntry(Setup."Loan Offer Job Queue Entry ID", JobLoanOfferTok, LoanOfferJobDescTxt, Setup."Loan Offer Start Time");
        end else
            HoldJobQueueEntry(Setup."Loan Offer Job Queue Entry ID");
        Setup.Modify();
    end;

    procedure FilterJobQueueEntries(var JobQueueEntry: Record "Job Queue Entry")
    begin
        JobQueueEntry.Reset();
        JobQueueEntry.SetRange("Object Type to Run", JobQueueEntry."Object Type to Run"::Codeunit);
        JobQueueEntry.SetRange("Object ID to Run", Codeunit::"Smart Cash Lifecycle Job");
    end;

    local procedure CreateOrUpdateJobQueueEntry(EntryId: Guid; JobParameter: Text[250]; Description: Text[250]; StartTime: Time): Guid
    var
        JobQueueEntry: Record "Job Queue Entry";
        NextRunDateFormula: DateFormula;
        FirstRun: DateTime;
    begin
        // Reuse the entry we created before; otherwise look for one with the same parameter.
        if IsNullGuid(EntryId) or not JobQueueEntry.Get(EntryId) then begin
            FilterJobQueueEntries(JobQueueEntry);
            JobQueueEntry.SetRange("Parameter String", JobParameter);
            if not JobQueueEntry.FindFirst() then begin
                JobQueueEntry.Init();
                JobQueueEntry.ID := CreateGuid();
                JobQueueEntry."Object Type to Run" := JobQueueEntry."Object Type to Run"::Codeunit;
                JobQueueEntry."Object ID to Run" := Codeunit::"Smart Cash Lifecycle Job";
                JobQueueEntry."Parameter String" := JobParameter;
                JobQueueEntry.Status := JobQueueEntry.Status::"On Hold";
                JobQueueEntry.Insert(true);
            end;
        end;

        if JobQueueEntry.Status <> JobQueueEntry.Status::"On Hold" then
            JobQueueEntry.SetStatus(JobQueueEntry.Status::"On Hold");

        if StartTime = 0T then
            StartTime := 003000T;
        Evaluate(NextRunDateFormula, '<1D>');
        JobQueueEntry.Description := Description;
        JobQueueEntry."Job Queue Category Code" := JobCategoryTok;
        JobQueueEntry."Earliest Start Date/Time" := 0DT;
        JobQueueEntry.Validate("Next Run Date Formula", NextRunDateFormula);
        JobQueueEntry.Validate("Starting Time", StartTime);
        JobQueueEntry."Maximum No. of Attempts to Run" := 3;
        JobQueueEntry."Rerun Delay (sec.)" := 900;
        JobQueueEntry."Run in User Session" := false;

        // First run: today at the start time if that is still ahead, otherwise tomorrow.
        // A missed run today is picked up by the catch-up or by "Run Missed Jobs Now".
        FirstRun := CreateDateTime(Today(), StartTime);
        if FirstRun <= CurrentDateTime() then
            FirstRun := CreateDateTime(Today() + 1, StartTime);
        JobQueueEntry."Earliest Start Date/Time" := FirstRun;
        JobQueueEntry.Modify(true);

        Codeunit.Run(Codeunit::"Job Queue - Enqueue", JobQueueEntry);
        exit(JobQueueEntry.ID);
    end;

    local procedure HoldJobQueueEntry(EntryId: Guid)
    var
        JobQueueEntry: Record "Job Queue Entry";
    begin
        if IsNullGuid(EntryId) or not JobQueueEntry.Get(EntryId) then
            exit;
        if JobQueueEntry.Status <> JobQueueEntry.Status::"On Hold" then
            JobQueueEntry.SetStatus(JobQueueEntry.Status::"On Hold");
    end;

    local procedure EnsureJobQueueCategory()
    var
        JobQueueCategory: Record "Job Queue Category";
    begin
        if JobQueueCategory.Get(JobCategoryTok) then
            exit;
        JobQueueCategory.Init();
        JobQueueCategory.Code := JobCategoryTok;
        JobQueueCategory.Description := JobCategoryDescTxt;
        JobQueueCategory.Insert(true);
    end;

    #endregion
}
