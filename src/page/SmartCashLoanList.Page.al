page 51022 "Smart Cash Loan List"
{
    Caption = 'Smart Cash Loans';
    CardPageID = Loans;
    DeleteAllowed = false;
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    PageType = List;
    SourceTable = Loans;
    SourceTableView = sorting("Disbursement Date") order(descending) where("Approval Status" = const(Posted));
    UsageCategory = Lists;
    ApplicationArea = All;

    layout
    {
        area(content)
        {
            repeater(Group)
            {
                field("No."; Rec."No.")
                {
                    ApplicationArea = All;
                }
                field("Account No."; Rec."Account No.")
                {
                    ApplicationArea = All;
                }
                field("Account Name"; Rec."Account Name")
                {
                    ApplicationArea = All;
                }
                field("Disbursement Date"; Rec."Disbursement Date")
                {
                    ApplicationArea = All;
                }
                field("Approved Amount"; Rec."Approved Amount")
                {
                    ApplicationArea = All;
                }
                field("Outstanding Balance"; Rec."Outstanding Balance")
                {
                    ApplicationArea = All;
                }
                field("Outstanding Bill"; Rec."Outstanding Bill")
                {
                    Caption = 'Outstanding Penalty';
                    ToolTip = 'Specifies the penalty charged on the loan that is still unpaid.';
                    ApplicationArea = All;
                }
                field(LifecycleStage; LifecycleStage)
                {
                    Caption = 'Lifecycle Stage';
                    ToolTip = 'Specifies where the loan is in the Smart Cash lifecycle as at today.';
                    StyleExpr = LifecycleStyle;
                    ApplicationArea = All;
                }
                field(DaysInArrears; DaysInArrears)
                {
                    Caption = 'Days Since Arrears Start';
                    ToolTip = 'Specifies the number of days from the disbursement date to today. The rollover fee is charged at 30 days unless the loan already has two Interest Due entries, and the penalty and deposit recovery at 60 days.';
                    BlankZero = true;
                    ApplicationArea = All;
                }
                field(LadderLimit; LadderLimit)
                {
                    Caption = 'Member Limit Step';
                    ToolTip = 'Specifies the member''s Smart Cash limit on the ladder (20,000 to 40,000) before the deposit cap. Three loans in a row for the full limit, each cleared by the due date, move it up 5,000; a late loan drops it back to 20,000.';
                    ApplicationArea = All;
                }
                field(LadderProgress; LadderProgress)
                {
                    Caption = 'On-time Loans Toward Next Step';
                    ToolTip = 'Specifies how many of the three on-time, full-limit loans needed for the next step the member has made.';
                    ApplicationArea = All;
                }
                field("Lifecycle Restart Date"; Rec."Lifecycle Restart Date")
                {
                    Caption = 'Count Restarted On';
                    ToolTip = 'No longer used: days are counted from the disbursement date.';
                    Visible = false;
                    ApplicationArea = All;
                }
                field(RolloverDueDate; RolloverDueDate)
                {
                    Caption = 'Rollover Due Date';
                    ToolTip = 'Specifies the date the loan rolls over (30 days after the arrears start date).';
                    ApplicationArea = All;
                }
                field("Rollover Date"; Rec."Rollover Date")
                {
                    Caption = 'Rolled Over On';
                    ToolTip = 'Specifies the date the rollover interest was charged on the loan.';
                    ApplicationArea = All;
                }
                field(PenaltyDueDate; PenaltyDueDate)
                {
                    Caption = 'Penalty / Default Due Date';
                    ToolTip = 'Specifies the date the default penalty is applied (60 days after the arrears start date).';
                    ApplicationArea = All;
                }
                field("Default Date"; Rec."Default Date")
                {
                    ToolTip = 'Specifies the date the loan was marked as defaulted and the penalty charged.';
                    ApplicationArea = All;
                }
                field(RecoveryDueDate; RecoveryDueDate)
                {
                    Caption = 'Deposit Recovery Due Date';
                    ToolTip = 'Specifies the date the arrears are recovered from the member''s share deposits (the same day the penalty is applied).';
                    ApplicationArea = All;
                }
                field(RecoveredFromDeposits; RecoveredFromDeposits)
                {
                    Caption = 'Recovered from Deposits';
                    ToolTip = 'Specifies the total amount recovered from the member''s share deposits for this loan.';
                    BlankZero = true;
                    ApplicationArea = All;

                    trigger OnDrillDown()
                    var
                        CustLedgerEntry: Record "Cust. Ledger Entry";
                    begin
                        SmartCashMgt.FilterDepositRecoveries(Rec, CustLedgerEntry);
                        Page.Run(0, CustLedgerEntry);
                    end;
                }
                field("Facility Blacklist Until"; Rec."Facility Blacklist Until")
                {
                    ToolTip = 'Specifies the date until which the member cannot take a new Smart Cash facility.';
                    StyleExpr = BlacklistStyle;
                    ApplicationArea = All;
                }
                field("Loan Status"; Rec."Loan Status")
                {
                    ApplicationArea = All;
                }
            }
        }
    }

    actions
    {
        area(processing)
        {
            group(ShowLoans)
            {
                Caption = 'Show';

                action(ShowAll)
                {
                    Caption = 'All Smart Cash Loans';
                    ToolTip = 'Removes the lifecycle filters.';
                    Image = ClearFilter;
                    ApplicationArea = All;

                    trigger OnAction()
                    begin
                        ClearLifecycleFilters();
                        CurrPage.Update(false);
                    end;
                }
                action(ShowActive)
                {
                    Caption = 'Active (Outstanding)';
                    ToolTip = 'Shows Smart Cash loans that still have a balance.';
                    Image = FilterLines;
                    ApplicationArea = All;

                    trigger OnAction()
                    begin
                        ClearLifecycleFilters();
                        Rec.SetFilter("Outstanding Balance", '>0');
                        CurrPage.Update(false);
                    end;
                }
                action(ShowRolledOver)
                {
                    Caption = 'Rolled Over (Not Defaulted)';
                    ToolTip = 'Shows loans that have rolled over but have not yet been defaulted.';
                    Image = FilterLines;
                    ApplicationArea = All;

                    trigger OnAction()
                    begin
                        ClearLifecycleFilters();
                        Rec.SetFilter("Rollover Date", '<>%1', 0D);
                        Rec.SetRange("Default Date", 0D);
                        Rec.SetFilter("Outstanding Balance", '>0');
                        CurrPage.Update(false);
                    end;
                }
                action(ShowDefaulted)
                {
                    Caption = 'Defaulted';
                    ToolTip = 'Shows loans that have been defaulted and penalised.';
                    Image = FilterLines;
                    ApplicationArea = All;

                    trigger OnAction()
                    begin
                        ClearLifecycleFilters();
                        Rec.SetFilter("Default Date", '<>%1', 0D);
                        CurrPage.Update(false);
                    end;
                }
                action(ShowBlacklisted)
                {
                    Caption = 'Currently Blacklisted';
                    ToolTip = 'Shows loans whose member is blacklisted from new Smart Cash facilities as at today.';
                    Image = FilterLines;
                    ApplicationArea = All;

                    trigger OnAction()
                    begin
                        ClearLifecycleFilters();
                        Rec.SetFilter("Facility Blacklist Until", '>=%1', Today);
                        CurrPage.Update(false);
                    end;
                }
            }
            action(RunLifecycle)
            {
                Caption = 'Run Default Lifecycle';
                ToolTip = 'Applies the 30-day rollover interest, the 60-day default penalty and blacklist, and recovers defaulted Smart Cash loans from deposits.';
                Image = Process;
                RunObject = Report "Loan Default Lifecycle";
                ApplicationArea = All;
            }
            action(ReverseLifecycle)
            {
                Caption = 'Delete Lifecycle Postings';
                ToolTip = 'Permanently deletes the rollover interest, default penalty and deposit recovery entries with a document no. and posting date, so the lifecycle can be run again with the correct amounts. Administrators only.';
                Image = Delete;
                RunObject = Report "Delete Smart Cash Lifecycle";
                ApplicationArea = All;
            }
            action(ResetLifecycle)
            {
                Caption = 'Reset Lifecycle';
                ToolTip = 'Deletes the lifecycle postings and clears the loans'' rollover, penalty, default and blacklist dates, so the Loan Default Lifecycle can be redone. Administrators only.';
                Image = ResetStatus;
                RunObject = Report "Reset Smart Cash Lifecycle";
                ApplicationArea = All;
            }
            action(DeletedEntries)
            {
                Caption = 'Deleted Lifecycle Entries';
                ToolTip = 'Shows the copies of the lifecycle ledger entries that were deleted, with who deleted them and when.';
                Image = Log;
                RunObject = Page "Smart Cash Deleted Entries";
                ApplicationArea = All;
            }
            action(RolloverReminder)
            {
                Caption = 'Send Rollover Reminders';
                ToolTip = 'Sends an SMS to members whose Smart Cash loan rolls over in 1 to 3 days.';
                Image = SendTo;
                RunObject = Report "Smart Cash Rollover Reminder";
                ApplicationArea = All;
            }
            action(LifecycleSetup)
            {
                Caption = 'Lifecycle Setup';
                ToolTip = 'Sets up the daily job queue run and the catch-up for the Smart Cash lifecycle and reminders.';
                Image = Setup;
                RunObject = Page "Smart Cash Lifecycle Setup";
                ApplicationArea = All;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process';

                actionref(ShowActive_Promoted; ShowActive) { }
                actionref(ShowRolledOver_Promoted; ShowRolledOver) { }
                actionref(ShowDefaulted_Promoted; ShowDefaulted) { }
                actionref(ShowBlacklisted_Promoted; ShowBlacklisted) { }
                actionref(ShowAll_Promoted; ShowAll) { }
                actionref(RunLifecycle_Promoted; RunLifecycle) { }
                actionref(ReverseLifecycle_Promoted; ReverseLifecycle) { }
                actionref(ResetLifecycle_Promoted; ResetLifecycle) { }
                actionref(RolloverReminder_Promoted; RolloverReminder) { }
                actionref(LifecycleSetup_Promoted; LifecycleSetup) { }
            }
        }
    }

    trigger OnOpenPage()
    begin
        // Locked filter: this list only ever shows Smart Cash loans.
        Rec.FilterGroup(2);
        Rec.SetRange("Product Type", SmartCashMgt.SmartCashProductCode());
        Rec.FilterGroup(0);
        Rec.SetRange("Date Filter", 0D, Today);

        StartCatchUp();
    end;

    trigger OnAfterGetRecord()
    var
        LifecycleLoan: Record Loans;
    begin
        // Work on a copy so the list's own filters are left untouched.
        LifecycleLoan := Rec;
        SmartCashMgt.PrepareLifecycleLoan(LifecycleLoan, Today);

        RolloverDueDate := SmartCashMgt.GetRolloverDueDate(LifecycleLoan);
        PenaltyDueDate := SmartCashMgt.GetPenaltyDueDate(LifecycleLoan);
        RecoveryDueDate := SmartCashMgt.GetRecoveryDueDate(LifecycleLoan);
        DaysInArrears := SmartCashMgt.GetDaysInArrears(LifecycleLoan, Today);
        RecoveredFromDeposits := SmartCashMgt.GetRecoveredFromDeposits(LifecycleLoan);
        SmartCashMgt.GetLifecycleStage(LifecycleLoan, Today, RecoveredFromDeposits, LifecycleStage, LifecycleStyle);
        SmartCashMgt.GetBlacklistStatus(LifecycleLoan, Today, BlacklistStatus, BlacklistStyle);
        if BlacklistStyle = 'Favorable' then
            BlacklistStyle := 'Standard';
        LadderLimit := SmartCashMgt.GetLadderLimit(Rec."Account No.", LadderRun);
        if LadderLimit >= SmartCashMgt.LadderMaxLimit() then
            LadderProgress := TopStepTxt
        else
            LadderProgress := StrSubstNo(LadderProgressTxt, LadderRun, SmartCashMgt.LadderLoansPerStep());
    end;

    var
        SmartCashMgt: Codeunit "Smart Cash Lifecycle Mgt.";
        LifecycleStage: Text;
        LifecycleStyle: Text;
        BlacklistStatus: Text;
        BlacklistStyle: Text;
        RolloverDueDate: Date;
        PenaltyDueDate: Date;
        RecoveryDueDate: Date;
        DaysInArrears: Integer;
        RecoveredFromDeposits: Decimal;
        LadderLimit: Decimal;
        LadderRun: Integer;
        LadderProgress: Text;
        LadderProgressTxt: Label '%1 of %2', Comment = '%1 = on-time loans so far, %2 = loans needed';
        TopStepTxt: Label 'Top step';

    local procedure StartCatchUp()
    var
        TriggerRec: Record Integer;
        Scheduler: Codeunit "Smart Cash Lifecycle Scheduler";
    begin
        // Starts today's missed run in the background, if enabled. Never blocks or errors the page.
        if Database.IsInWriteTransaction() then
            exit;
        TriggerRec.Number := Scheduler.CatchUpFromListOpen();
        if not Codeunit.Run(Codeunit::"Smart Cash Lifecycle Scheduler", TriggerRec) then
            ClearLastError();
    end;

    local procedure ClearLifecycleFilters()
    begin
        Rec.SetRange("Outstanding Balance");
        Rec.SetRange("Rollover Date");
        Rec.SetRange("Default Date");
        Rec.SetRange("Facility Blacklist Until");
    end;
}
