report 50807 "Reset Smart Cash Lifecycle"
{
    ApplicationArea = All;
    Caption = 'Reset Smart Cash Loan Default Lifecycle';
    UsageCategory = Tasks;
    ProcessingOnly = true;
    Permissions = tabledata "Gen. Journal Line" = rd;

    // Puts Smart Cash loans back to the state before the Loan Default Lifecycle ran, so the process can be redone:
    // - PERMANENTLY deletes the lifecycle postings (30-day rollover interest, default penalty and deposit recovery),
    //   all of them or those posted from a date. Same safeguards as Delete Smart Cash Lifecycle Entries, and a copy
    //   of every deleted entry is kept in Smart Cash Deleted Entries.
    // - Clears the loans' Rollover Date, Penalty Applied Date, Default Date and Facility Blacklist Until.
    // - The arrears count is not restarted: days are always counted from the disbursement date. The old
    //   Restart Count From option is hidden and no longer sets the Lifecycle Restart Date.
    // - Optionally deletes unposted lines in the SMARTCASH journal batch and clears the setup's last run date,
    //   so the daily catch-up runs the lifecycle again.
    // Administrators only. Everything is checked first and confirmed; if anything fails nothing is changed.

    dataset
    {
        dataitem(Loan; Loans)
        {
            RequestFilterFields = "No.", "Account No.", "Disbursement Date";

            trigger OnPreDataItem()
            begin
                Loan.SetRange("Product Type", SmartCashMgt.SmartCashProductCode());
            end;

            trigger OnAfterGetRecord()
            var
                EntriesFound: Integer;
                LoanTouched: Boolean;
            begin
                EntriesFound := Deletion.CollectEntries(Loan, FromDate, 0D, '', Deletion.RolloverDescription("No."), RolloverTotal);
                RolloverCount += EntriesFound;
                LoanTouched := EntriesFound > 0;

                EntriesFound := Deletion.CollectEntries(Loan, FromDate, 0D, '', Deletion.PenaltyDescription("No."), PenaltyTotal);
                PenaltyCount += EntriesFound;
                LoanTouched := LoanTouched or (EntriesFound > 0);

                EntriesFound := Deletion.CollectEntries(Loan, FromDate, 0D, '', Deletion.RecoveryDescription("No."), RecoveryTotal);
                RecoveryCount += EntriesFound;
                LoanTouched := LoanTouched or (EntriesFound > 0);

                // Clear the lifecycle dates set on or after the From Date (all of them when it is blank).
                if ("Rollover Date" <> 0D) and ("Rollover Date" >= FromDate) then begin
                    "Rollover Date" := 0D;
                    LoanTouched := true;
                end;
                if ("Penalty Applied Date" <> 0D) and ("Penalty Applied Date" >= FromDate) then begin
                    "Penalty Applied Date" := 0D;
                    LoanTouched := true;
                end;
                if ("Default Date" <> 0D) and ("Default Date" >= FromDate) then begin
                    "Default Date" := 0D;
                    LoanTouched := true;
                end;
                if ("Facility Blacklist Until" <> 0D) and ("Penalty Applied Date" = 0D) and ("Default Date" = 0D) then begin
                    "Facility Blacklist Until" := 0D;
                    LoanTouched := true;
                end;

                // Restart the arrears count: the 30 and 60 days are counted from this date.
                // (Hidden option, always blank: days are counted from the disbursement date.)
                if (RestartDate <> 0D) and ("Lifecycle Restart Date" <> RestartDate) then begin
                    "Lifecycle Restart Date" := RestartDate;
                    LoanTouched := true;
                end;

                if LoanTouched then begin
                    Modify(true);
                    LoanCount += 1;
                end;
            end;
        }
    }

    requestpage
    {
        SaveValues = false;

        layout
        {
            area(Content)
            {
                group(Options)
                {
                    field(FromDateField; FromDate)
                    {
                        ApplicationArea = All;
                        Caption = 'Reset From Posting Date';
                        ToolTip = 'Specifies the first posting date to reset. Lifecycle entries posted on or after this date are deleted and the loan lifecycle dates from this date are cleared. Leave it blank to reset everything.';
                    }
                    field(RestartDateField; RestartDate)
                    {
                        ApplicationArea = All;
                        Caption = 'Restart Count From';
                        Visible = false;
                        ToolTip = 'Specifies the date from which the days are counted again for every loan in the filter. Days Since Arrears Start goes back to zero on this date, the rollover falls due 30 days later and the penalty 60 days later. A repayment after this date still restarts the count. Leave it blank to leave the count as it is.';
                    }
                    field(ClearJournalField; ClearJournal)
                    {
                        ApplicationArea = All;
                        Caption = 'Delete Unposted Lifecycle Journal Lines';
                        ToolTip = 'Specifies whether to delete the lines that the lifecycle left in the SMARTCASH journal batch without posting.';
                    }
                    field(ClearLastRunField; ClearLastRun)
                    {
                        ApplicationArea = All;
                        Caption = 'Clear Last Lifecycle Run Date';
                        ToolTip = 'Specifies whether to clear the last run date in Smart Cash Lifecycle Setup, so the daily catch-up runs the lifecycle again today.';
                    }
                }
            }
        }
    }

    trigger OnInitReport()
    begin
        RestartDate := 0D;
        ClearJournal := true;
        ClearLastRun := true;
    end;

    trigger OnPreReport()
    var
        DocMngt: Codeunit "Doc. Mngt";
    begin
        DocMngt.PermissionOnRecRestrict(CopyStr(UserId(), 1, 100));
    end;

    trigger OnPostReport()
    var
        GenJournalLine: Record "Gen. Journal Line";
        Setup: Record "Smart Cash Lifecycle Setup";
        JournalLineCount: Integer;
        Question: Text;
    begin
        if ClearJournal then begin
            GenJournalLine.SetRange("Journal Batch Name", SmartCashMgt.LifecycleBatchName());
            JournalLineCount := GenJournalLine.Count();
        end;

        if (LoanCount = 0) and (Deletion.TransactionCount() = 0) and (JournalLineCount = 0) then begin
            if GuiAllowed() then
                Message(NothingFoundMsg, FromDateText());
            exit;
        end;

        // Check everything before anything is deleted.
        Deletion.CheckTransactions();

        if GuiAllowed() then begin
            Question := StrSubstNo(ConfirmQst, FromDateText(), LoanCount, Deletion.TransactionCount(),
                RolloverCount, RolloverTotal, PenaltyCount, PenaltyTotal, RecoveryCount, RecoveryTotal, JournalLineCount) +
                StrSubstNo(ConfirmRestartQst, RestartDateText()) + ConfirmWarningQst;
            if not Confirm(Question, false) then
                Error(''); // Rolls back the loan date changes; nothing is deleted.
        end;

        DeletedCount := Deletion.DeleteTransactions();

        if JournalLineCount > 0 then
            GenJournalLine.DeleteAll(true);

        if ClearLastRun then
            if Setup.Get() then begin
                Setup."Last Lifecycle Run Date" := 0D;
                Setup.Modify();
            end;

        if GuiAllowed() then
            Message(DoneMsg, LoanCount, RolloverTotal, PenaltyTotal, RecoveryTotal, DeletedCount, JournalLineCount, RestartDateText());
    end;

    var
        SmartCashMgt: Codeunit "Smart Cash Lifecycle Mgt.";
        Deletion: Codeunit "Smart Cash Entry Deletion";
        FromDate: Date;
        RestartDate: Date;
        ClearJournal: Boolean;
        ClearLastRun: Boolean;
        LoanCount: Integer;
        RolloverCount: Integer;
        PenaltyCount: Integer;
        RecoveryCount: Integer;
        DeletedCount: Integer;
        RolloverTotal: Decimal;
        PenaltyTotal: Decimal;
        RecoveryTotal: Decimal;
        AllDatesTxt: Label 'all dates';
        FromDateTxt: Label 'from %1', Comment = '%1 = date';
        NotRestartedTxt: Label 'not restarted';
        NothingFoundMsg: Label 'There is nothing to reset (%1): no Smart Cash lifecycle entries, lifecycle dates or journal lines were found.', Comment = '%1 = date range';
        ConfirmQst: Label 'RESET the Smart Cash Loan Default Lifecycle (%1)?\\Loans reset: %2\Transactions to delete: %3\Rollover interest: %4 entries, total %5\Default penalties: %6 entries, total %7\Deposit recoveries: %8 entries, total %9\Unposted journal lines: %10', Comment = '%1 = date range, %2 = loans, %3 = transactions, %4/%6/%8 = entry counts, %5/%7/%9 = totals, %10 = journal lines';
        ConfirmRestartQst: Label '\Day count restarts from: %1', Comment = '%1 = date';
        ConfirmWarningQst: Label '\\The postings are PERMANENTLY deleted (a copy is kept in Smart Cash Deleted Entries) and the loans'' rollover, penalty, default and blacklist dates are cleared. This cannot be undone.';
        DoneMsg: Label 'The Smart Cash Loan Default Lifecycle was reset for %1 loan(s).\Rollover interest deleted: %2\Default penalties deleted: %3\Deposit recoveries deleted: %4\Ledger entries deleted (all tables): %5\Journal lines deleted: %6\Day count restarts from: %7\\Run Loan Default Lifecycle to redo the process.', Comment = '%1 = loans, %2/%3/%4 = totals, %5 = entry count, %6 = journal lines, %7 = restart date';

    local procedure RestartDateText(): Text
    begin
        if RestartDate = 0D then
            exit(NotRestartedTxt);
        exit(Format(RestartDate));
    end;

    local procedure FromDateText(): Text
    begin
        if FromDate = 0D then
            exit(AllDatesTxt);
        exit(StrSubstNo(FromDateTxt, FromDate));
    end;
}
