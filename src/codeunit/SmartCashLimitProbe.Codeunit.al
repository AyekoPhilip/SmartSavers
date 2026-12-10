codeunit 50807 "Smart Cash Limit Probe"
{
    // Single instance so the limit set inside OnRun is still there after the rollback.
    SingleInstance = true;

    // Works out a member's Smart Cash loan limit with the same credit score engine the mobile
    // channel uses, without leaving anything behind.
    //
    // The engine logs a failed mobile loan request (DSC Mobile Loan) for every member who does not
    // qualify, and rewrites the member's scoring records. Sending offers would otherwise fill the
    // failed-request list with thousands of members who never asked for a loan. So OnRun ends with
    // an error, which rolls all of that back; the limit survives in this instance's variables.
    //
    // Use: Probe.SetMember(...); Commit(); if Probe.Run() then; Limit := Probe.GetLimit();
    // Codeunit.Run needs no open write transaction, so the caller commits first.

    trigger OnRun()
    var
        ScoreEngine: Codeunit "Rcv07 Credit Score Engine Mgt.";
    begin
        LimitAmount := 0;
        Completed := false;
        LimitAmount := ScoreEngine.GetQualifyingAmt(MemberNo, ProductCode, 90, false);
        Completed := true;
        // Roll back the engine's log and scoring records.
        Error('');
    end;

    var
        MemberNo: Code[100];
        ProductCode: Code[20];
        LimitAmount: Decimal;
        Completed: Boolean;

    procedure SetMember(NewMemberNo: Code[100]; NewProductCode: Code[20])
    begin
        MemberNo := NewMemberNo;
        ProductCode := NewProductCode;
        LimitAmount := 0;
        Completed := false;
    end;

    /// <summary>
    /// The member's limit; 0 when the member does not qualify or the engine failed.
    /// </summary>
    procedure GetLimit(): Decimal
    begin
        if not Completed then
            exit(0);
        exit(LimitAmount);
    end;

    /// <summary>
    /// False when the engine raised a real error for this member (not the deliberate rollback).
    /// </summary>
    procedure EngineCompleted(): Boolean
    begin
        exit(Completed);
    end;
}
