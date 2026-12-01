namespace SaccoDB.SaccoDB;

using Microsoft.Sales.Receivables;
using System.Utilities;
using System.IO;

report 90031 "Loan Monthly Analysis"
{
    ApplicationArea = All;
    Caption = 'Loan Monthly Analysis';
    UsageCategory = ReportsAndAnalysis;
    RDLCLayout = './src/report_layout/LoanMonthlyAnalysis.rdl';
    dataset
    {
        dataitem(Loans; Loans)
        {
            DataItemTableView = sorting("No.");
            RequestFilterFields = "No.", "Account No.", "Product Type", "Loan Status";
            column(CompanyName; CompanyProperty.DisplayName()) { }
            column(PeriodText; PeriodText) { }
            column(LoanNo; "No.") { }
            column(AccountNo; "Account No.") { }
            column(AccountName; "Account Name") { }
            column(ProductDescription; "Product Description") { }
            column(DisbursementDate; Format("Disbursement Date", 0, '<Day,2>/<Month,2>/<Year4>')) { }
            column(ApprovedAmount; "Approved Amount") { }
            column(OpeningBalance; OpeningBalance) { }
            dataitem(MonthLoop; Integer)
            {
                DataItemTableView = sorting(Number) where(Number = filter(1 .. 12));
                column(MonthNo; Number) { }
                column(MonthName; MonthName) { }
                column(InterestCharged; InterestCharged[Number]) { }
                column(InterestPaid; InterestPaid[Number]) { }
                column(ExpectedPrincipal; ExpectedPrincipal[Number]) { }
                column(PrincipalPaid; PrincipalPaid[Number]) { }
                column(PrincipalArrears; PrincipalArrears[Number]) { }
                column(InterestArrears; InterestArrears[Number]) { }
                column(DaysInArrears; DaysInArrears[Number]) { }
                column(PrincipalBalance; PrincipalBal[Number]) { }
                column(InterestBalance; InterestBal[Number]) { }
                column(OutstandingBalance; OutstandingBal[Number]) { }
                column(OpeningForTotal; OpeningForTotal) { }

                trigger OnAfterGetRecord()
                begin
                    MonthName := Format(MonthStart[Number], 0, '<Month Text,3> <Year4>');
                    if Number = 1 then
                        OpeningForTotal := OpeningBalance
                    else
                        OpeningForTotal := 0;
                end;
            }

            trigger OnPreDataItem()
            begin
                SetFilter("Disbursement Date", '<>%1&..%2', 0D, EndDate);
            end;

            trigger OnAfterGetRecord()
            begin
                if not CalculateLoan("No.") then
                    CurrReport.Skip();
                if ExportToExcel then
                    AddExcelLine(Loans);
            end;
        }
    }
    requestpage
    {
        SaveValues = true;
        layout
        {
            area(Content)
            {
                group(Options)
                {
                    Caption = 'Options';
                    field(StartDateField; StartDate)
                    {
                        ApplicationArea = All;
                        Caption = 'Start Date';
                        ToolTip = 'Specifies the first day of the first month to analyse, for example 01/01/2026. The report covers 12 months from this date.';
                    }
                    field(OnlyWithActivityField; OnlyWithActivity)
                    {
                        ApplicationArea = All;
                        Caption = 'Only Loans with Transactions in Period';
                        ToolTip = 'Specifies that loans with no interest, repayment or disbursement posted in the 12 months are left out.';
                    }
                    field(ExportToExcelField; ExportToExcel)
                    {
                        ApplicationArea = All;
                        Caption = 'Export to Excel';
                        ToolTip = 'Specifies that the analysis is also downloaded as an Excel workbook, with the months across the sheet.';
                    }
                }
            }
        }

        trigger OnOpenPage()
        begin
            if StartDate = 0D then
                StartDate := DMY2Date(1, 1, Date2DMY(WorkDate(), 3));
        end;
    }

    trigger OnPreReport()
    var
        i: Integer;
    begin
        if StartDate = 0D then
            Error(StartDateMissingErr);
        if Date2DMY(StartDate, 1) <> 1 then
            Error(StartDateNotFirstErr, StartDate);

        for i := 1 to 12 do
            MonthStart[i] := CalcDate(StrSubstNo('<%1M>', i - 1), StartDate);
        EndDate := CalcDate('<12M-1D>', StartDate);
        PeriodText := StrSubstNo(PeriodLbl, Format(StartDate, 0, '<Day,2>/<Month,2>/<Year4>'), Format(EndDate, 0, '<Day,2>/<Month,2>/<Year4>'));

        MeasureCount := 10;
        if ExportToExcel then
            AddExcelHeader();
    end;

    trigger OnPostReport()
    begin
        if ExportToExcel then
            FinishExcel();
    end;

    // Measure m (1..MeasureCount) for month i, in the same order as the printed layout
    local procedure GetMeasure(m: Integer; i: Integer): Decimal
    begin
        case m of
            1:
                exit(InterestCharged[i]);
            2:
                exit(InterestPaid[i]);
            3:
                exit(ExpectedPrincipal[i]);
            4:
                exit(PrincipalPaid[i]);
            5:
                exit(PrincipalArrears[i]);
            6:
                exit(InterestArrears[i]);
            7:
                exit(DaysInArrears[i]);
            8:
                exit(PrincipalBal[i]);
            9:
                exit(InterestBal[i]);
            10:
                exit(OutstandingBal[i]);
        end;
    end;

    local procedure GetMeasureCaption(m: Integer): Text
    begin
        case m of
            1:
                exit('Interest Charged');
            2:
                exit('Interest Paid');
            3:
                exit('Expected Principal');
            4:
                exit('Principal Paid');
            5:
                exit('Principal Arrears');
            6:
                exit('Interest Arrears');
            7:
                exit('Days in Arrears');
            8:
                exit('Principal Balance');
            9:
                exit('Interest Balance');
            10:
                exit('Outstanding Balance');
        end;
    end;

    local procedure AddExcelHeader()
    var
        i: Integer;
        m: Integer;
    begin
        TempExcelBuffer.Reset();
        TempExcelBuffer.DeleteAll();
        Clear(TotOpening);
        Clear(TotMeasure);

        TempExcelBuffer.NewRow();
        AddText(CompanyProperty.DisplayName(), true);
        TempExcelBuffer.NewRow();
        AddText(StrSubstNo('%1 - %2', ReportTitleLbl, PeriodText), true);
        TempExcelBuffer.NewRow();

        // Month names row (the month name sits above its first column)
        TempExcelBuffer.NewRow();
        for i := 1 to 7 do
            AddText('', true);
        for i := 1 to 12 do begin
            AddText(Format(MonthStart[i], 0, '<Month Text> <Year4>'), true);
            for m := 2 to MeasureCount do
                AddText('', true);
        end;

        TempExcelBuffer.NewRow();
        AddText('Loan No.', true);
        AddText('Member No.', true);
        AddText('Name', true);
        AddText('Product', true);
        AddText('Disbursed On', true);
        AddText('Approved Amount', true);
        AddText('Opening Balance', true);
        for i := 1 to 12 do
            for m := 1 to MeasureCount do
                AddText(GetMeasureCaption(m), true);
    end;

    local procedure AddExcelLine(Loan: Record Loans)
    var
        i: Integer;
        m: Integer;
        Value: Decimal;
    begin
        TempExcelBuffer.NewRow();
        AddText(Loan."No.", false);
        AddText(Loan."Account No.", false);
        AddText(Loan."Account Name", false);
        AddText(Loan."Product Description", false);
        TempExcelBuffer.AddColumn(Loan."Disbursement Date", false, '', false, false, false, '', TempExcelBuffer."Cell Type"::Date);
        AddAmount(Loan."Approved Amount", false, false);
        AddAmount(OpeningBalance, false, false);
        TotOpening += OpeningBalance;
        for i := 1 to 12 do
            for m := 1 to MeasureCount do begin
                Value := GetMeasure(m, i);
                AddAmount(Value, false, m = 7);
                if m = 7 then begin
                    // Days in arrears: the total row shows the highest, not the sum
                    if Value > TotMeasure[i, m] then
                        TotMeasure[i, m] := Value;
                end else
                    TotMeasure[i, m] += Value;
            end;
    end;

    local procedure FinishExcel()
    var
        i: Integer;
        m: Integer;
    begin
        TempExcelBuffer.NewRow();
        AddText('TOTAL', true);
        for i := 1 to 5 do
            AddText('', true);
        AddAmount(TotOpening, true, false);
        for i := 1 to 12 do
            for m := 1 to MeasureCount do
                AddAmount(TotMeasure[i, m], true, m = 7);

        TempExcelBuffer.CreateNewBook(ReportTitleLbl);
        TempExcelBuffer.WriteSheet(ReportTitleLbl, CompanyName(), UserId());
        TempExcelBuffer.CloseBook();
        TempExcelBuffer.SetFriendlyFilename(StrSubstNo('%1 %2', ReportTitleLbl, Format(StartDate, 0, '<Year4>-<Month,2>')));
        TempExcelBuffer.OpenExcel();
    end;

    local procedure AddText(Value: Text; Bold: Boolean)
    begin
        TempExcelBuffer.AddColumn(Value, false, '', Bold, false, false, '', TempExcelBuffer."Cell Type"::Text);
    end;

    local procedure AddAmount(Value: Decimal; Bold: Boolean; WholeNumber: Boolean)
    var
        NumFormat: Text[30];
    begin
        NumFormat := '#,##0.00';
        if WholeNumber then
            NumFormat := '#,##0';
        TempExcelBuffer.AddColumn(Value, false, '', Bold, false, false, NumFormat, TempExcelBuffer."Cell Type"::Number);
    end;

    local procedure CalculateLoan(LoanNo: Code[20]): Boolean
    var
        DetCustLedgEntry: Record "Detailed Cust. Ledg. Entry";
        RepaymentSchedule: Record "Repayment Schedule";
        MonthIdx: Integer;
        RunningPrincipal: Decimal;
        RunningInterest: Decimal;
        CumExpected: Decimal;
        CumPrincipalPaid: Decimal;
        CumExpectedInterest: Decimal;
        CumInterestPaid: Decimal;
        CumScheduled: Decimal;
        InstalmentDates: List of [Date];
        InstalmentCumDue: List of [Decimal];
        HasActivity: Boolean;
    begin
        Clear(DaysInArrears);
        Clear(PrincipalArrears);
        Clear(ExpectedInterest);
        Clear(InterestArrears);
        Clear(PrincipalDisbursed);
        Clear(PrincipalBal);
        Clear(InterestBal);
        Clear(InterestCharged);
        Clear(InterestPaid);
        Clear(ExpectedPrincipal);
        Clear(PrincipalPaid);
        Clear(OutstandingBal);

        // Opening balance: principal + interest posted before the start date
        // (penalty, insurance and ledger fee entries are excluded)
        DetCustLedgEntry.SetCurrentKey("Posting Date");
        DetCustLedgEntry.SetRange("Loan No.", LoanNo);
        DetCustLedgEntry.SetRange("Entry Type", DetCustLedgEntry."Entry Type"::"Initial Entry");
        DetCustLedgEntry.SetFilter("Posting Date", '..%1', StartDate - 1);
        DetCustLedgEntry.SetFilter("Transaction Type", '%1|%2',
            DetCustLedgEntry."Transaction Type"::Loan,
            DetCustLedgEntry."Transaction Type"::Repayment);
        DetCustLedgEntry.CalcSums("Amount (LCY)");
        RunningPrincipal := DetCustLedgEntry."Amount (LCY)";
        // Principal repaid before the start date (for arrears)
        DetCustLedgEntry.SetRange("Transaction Type", DetCustLedgEntry."Transaction Type"::Repayment);
        DetCustLedgEntry.CalcSums("Amount (LCY)");
        CumPrincipalPaid := -DetCustLedgEntry."Amount (LCY)";
        // Interest paid before the start date (for arrears)
        DetCustLedgEntry.SetRange("Transaction Type", DetCustLedgEntry."Transaction Type"::"Interest Paid");
        DetCustLedgEntry.CalcSums("Amount (LCY)");
        CumInterestPaid := -DetCustLedgEntry."Amount (LCY)";
        DetCustLedgEntry.SetFilter("Transaction Type", '%1|%2',
            DetCustLedgEntry."Transaction Type"::"Interest Due",
            DetCustLedgEntry."Transaction Type"::"Interest Paid");
        DetCustLedgEntry.CalcSums("Amount (LCY)");
        RunningInterest := DetCustLedgEntry."Amount (LCY)";
        OpeningBalance := RunningPrincipal + RunningInterest;

        // Movements inside the 12 months (principal + interest only)
        DetCustLedgEntry.SetFilter("Transaction Type", '%1|%2|%3|%4',
            DetCustLedgEntry."Transaction Type"::Loan,
            DetCustLedgEntry."Transaction Type"::Repayment,
            DetCustLedgEntry."Transaction Type"::"Interest Due",
            DetCustLedgEntry."Transaction Type"::"Interest Paid");
        DetCustLedgEntry.SetRange("Posting Date", StartDate, EndDate);
        DetCustLedgEntry.SetLoadFields("Posting Date", "Amount (LCY)", "Transaction Type");
        if DetCustLedgEntry.FindSet() then
            repeat
                MonthIdx := MonthIndex(DetCustLedgEntry."Posting Date");
                case DetCustLedgEntry."Transaction Type" of
                    DetCustLedgEntry."Transaction Type"::"Interest Due":
                        InterestCharged[MonthIdx] += DetCustLedgEntry."Amount (LCY)";
                    DetCustLedgEntry."Transaction Type"::"Interest Paid":
                        InterestPaid[MonthIdx] += -DetCustLedgEntry."Amount (LCY)";
                    DetCustLedgEntry."Transaction Type"::Repayment:
                        PrincipalPaid[MonthIdx] += -DetCustLedgEntry."Amount (LCY)";
                    DetCustLedgEntry."Transaction Type"::Loan:
                        PrincipalDisbursed[MonthIdx] += DetCustLedgEntry."Amount (LCY)";
                end;
                HasActivity := true;
            until DetCustLedgEntry.Next() = 0;

        // Running balances at each month end
        for MonthIdx := 1 to 12 do begin
            RunningPrincipal += PrincipalDisbursed[MonthIdx] - PrincipalPaid[MonthIdx];
            RunningInterest += InterestCharged[MonthIdx] - InterestPaid[MonthIdx];
            PrincipalBal[MonthIdx] := RunningPrincipal;
            InterestBal[MonthIdx] := RunningInterest;
            OutstandingBal[MonthIdx] := RunningPrincipal + RunningInterest;
        end;

        // Expected principal from the repayment schedule
        RepaymentSchedule.SetRange("No.", LoanNo);
        // Every instalment up to the end of the period is read in date order; the due dates and
        // the running total scheduled (principal + interest) are kept for the days-in-arrears count
        RepaymentSchedule.SetCurrentKey("No.", "Account No.", "Repayment Date");
        RepaymentSchedule.SetFilter("Repayment Date", '..%1', EndDate);
        RepaymentSchedule.SetLoadFields("Repayment Date", "Principal Repayment", "Monthly Interest");
        if RepaymentSchedule.FindSet() then
            repeat
                if RepaymentSchedule."Repayment Date" < StartDate then begin
                    CumExpected += RepaymentSchedule."Principal Repayment";
                    CumExpectedInterest += RepaymentSchedule."Monthly Interest";
                end else begin
                    MonthIdx := MonthIndex(RepaymentSchedule."Repayment Date");
                    ExpectedPrincipal[MonthIdx] += RepaymentSchedule."Principal Repayment";
                    ExpectedInterest[MonthIdx] += RepaymentSchedule."Monthly Interest";
                end;
                CumScheduled += RepaymentSchedule."Principal Repayment" + RepaymentSchedule."Monthly Interest";
                InstalmentDates.Add(RepaymentSchedule."Repayment Date");
                InstalmentCumDue.Add(CumScheduled);
            until RepaymentSchedule.Next() = 0;

        // Arrears at each month end = scheduled to date - paid to date (never below 0)
        for MonthIdx := 1 to 12 do begin
            CumExpected += ExpectedPrincipal[MonthIdx];
            CumPrincipalPaid += PrincipalPaid[MonthIdx];
            if CumExpected > CumPrincipalPaid then
                PrincipalArrears[MonthIdx] := CumExpected - CumPrincipalPaid
            else
                PrincipalArrears[MonthIdx] := 0;

            CumExpectedInterest += ExpectedInterest[MonthIdx];
            CumInterestPaid += InterestPaid[MonthIdx];
            if CumExpectedInterest > CumInterestPaid then
                InterestArrears[MonthIdx] := CumExpectedInterest - CumInterestPaid
            else
                InterestArrears[MonthIdx] := 0;

            DaysInArrears[MonthIdx] := CalcDaysInArrears(InstalmentDates, InstalmentCumDue,
                CumPrincipalPaid + CumInterestPaid, CalcDate('<CM>', MonthStart[MonthIdx]));
        end;

        if OnlyWithActivity then
            exit(HasActivity);
        exit(HasActivity or (OpeningBalance <> 0));
    end;

    // Days from the due date of the oldest instalment not yet covered by payments to the month end
    local procedure CalcDaysInArrears(InstalmentDates: List of [Date]; InstalmentCumDue: List of [Decimal]; TotalPaid: Decimal; MonthEnd: Date): Integer
    var
        i: Integer;
    begin
        for i := 1 to InstalmentDates.Count() do begin
            if InstalmentDates.Get(i) > MonthEnd then
                exit(0);
            if InstalmentCumDue.Get(i) > TotalPaid + 0.01 then
                exit(MonthEnd - InstalmentDates.Get(i));
        end;
        exit(0);
    end;

    local procedure MonthIndex(EntryDate: Date): Integer
    begin
        exit((Date2DMY(EntryDate, 3) - Date2DMY(StartDate, 3)) * 12 + Date2DMY(EntryDate, 2) - Date2DMY(StartDate, 2) + 1);
    end;

    var
        StartDate: Date;
        EndDate: Date;
        MonthStart: array[12] of Date;
        InterestCharged: array[12] of Decimal;
        InterestPaid: array[12] of Decimal;
        ExpectedPrincipal: array[12] of Decimal;
        PrincipalPaid: array[12] of Decimal;
        OutstandingBal: array[12] of Decimal;
        PrincipalDisbursed: array[12] of Decimal;
        PrincipalArrears: array[12] of Decimal;
        ExpectedInterest: array[12] of Decimal;
        InterestArrears: array[12] of Decimal;
        DaysInArrears: array[12] of Integer;
        PrincipalBal: array[12] of Decimal;
        InterestBal: array[12] of Decimal;
        OpeningBalance: Decimal;
        OpeningForTotal: Decimal;
        OnlyWithActivity: Boolean;
        ExportToExcel: Boolean;
        TempExcelBuffer: Record "Excel Buffer" temporary;
        TotOpening: Decimal;
        TotMeasure: array[12, 10] of Decimal;
        MeasureCount: Integer;
        ReportTitleLbl: Label 'Loan Monthly Analysis';
        MonthName: Text[30];
        PeriodText: Text;
        PeriodLbl: Label 'Period: %1 to %2', Comment = '%1 = start date, %2 = end date';
        StartDateMissingErr: Label 'Please enter a Start Date, for example 01/01/2026.';
        StartDateNotFirstErr: Label 'The Start Date %1 must be the first day of a month, for example 01/01/2026.', Comment = '%1 = start date';
}
