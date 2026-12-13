#import <mach-o/loader.h>
#import <string.h>
#import "Core/SGCore.h"
#import "SGSigning.h"

@interface SGCertificateInfo ()
+ (NSString *)hexOf:(NSData *)data;
+ (NSDate *)dateFromASN1Time:(NSString *)time;
@end

NSErrorDomain const SGSigningErrorDomain = @"spotifyglass.signing";

static NSError *signingError(SGBundleSignerError code, NSString *message) {
    return [NSError errorWithDomain:SGSigningErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey: message}];
}

#pragma mark - ASN.1

@implementation SGASN1

+ (BOOL)readAt:(NSUInteger *)offset inData:(NSData *)data tag:(uint8_t *)tag contents:(NSRange *)contents {
    const uint8_t *bytes = data.bytes;
    NSUInteger at = offset ? *offset : 0;
    if (at + 2 > data.length) return NO;
    if (tag) *tag = bytes[at];
    NSUInteger cursor = at + 1, length = bytes[cursor++];
    if (length & 0x80) {
        NSUInteger count = length & 0x7F;
        if (count == 0 || count > 4 || cursor + count > data.length) return NO;
        length = 0;
        for (NSUInteger i = 0; i < count; i++) length = (length << 8) | bytes[cursor++];
    }
    if (cursor + length > data.length) return NO;
    if (contents) *contents = NSMakeRange(cursor, length);
    if (offset) *offset = cursor + length;
    return YES;
}

@end

#pragma mark - certificate

@implementation SGCertificateInfo

+ (NSString *)hexOf:(NSData *)data {
    NSMutableString *hex = [NSMutableString string];
    const uint8_t *bytes = data.bytes;
    for (NSUInteger i = 0; i < data.length; i++) [hex appendFormat:@"%02x", bytes[i]];
    return hex;
}

// The X.509 layout, read with SGASN1: Certificate > tbsCertificate > [version] serial
// signature issuer validity subject. The validity holds two times and the subject's OU is the
// team, so neither needs a private Security symbol the SDK does not declare.
+ (instancetype)infoWithCertificate:(SecCertificateRef)certificate {
    if (!certificate) return nil;
    SGCertificateInfo *info = [SGCertificateInfo new];
    info.name = CFBridgingRelease(SecCertificateCopySubjectSummary(certificate));
    NSData *der = CFBridgingRelease(SecCertificateCopyData(certificate));
    NSUInteger outer = 0, tbs = 0;
    NSRange certificateContents, tbsContents;
    if (![SGASN1 readAt:&outer inData:der tag:NULL contents:&certificateContents]) return info;
    NSData *certificateBody = [der subdataWithRange:certificateContents];
    if (![SGASN1 readAt:&tbs inData:certificateBody tag:NULL contents:&tbsContents]) return info;
    NSData *tbsBody = [certificateBody subdataWithRange:tbsContents];

    NSUInteger cursor = 0;
    NSRange field;
    uint8_t tag = 0;
    if ([SGASN1 readAt:&cursor inData:tbsBody tag:&tag contents:&field] && tag == 0xA0) {
        // The explicit version, then the serial.
        if (![SGASN1 readAt:&cursor inData:tbsBody tag:&tag contents:&field]) return info;
    }
    if (tag == 0x02) info.serialNumber = [self hexOf:[tbsBody subdataWithRange:field]];
    // signature algorithm
    if (![SGASN1 readAt:&cursor inData:tbsBody tag:&tag contents:&field]) return info;
    // issuer
    if (![SGASN1 readAt:&cursor inData:tbsBody tag:&tag contents:&field]) return info;
    // validity
    if (![SGASN1 readAt:&cursor inData:tbsBody tag:&tag contents:&field]) return info;
    NSData *validity = [tbsBody subdataWithRange:field];
    NSUInteger v = 0;
    NSRange notAfter;
    if ([SGASN1 readAt:&v inData:validity tag:&tag contents:&notAfter] &&
        [SGASN1 readAt:&v inData:validity tag:&tag contents:&notAfter]) {
        NSString *time = [[NSString alloc] initWithData:[validity subdataWithRange:notAfter] encoding:NSASCIIStringEncoding];
        info.expiration = [self dateFromASN1Time:time];
    }
    // subject: find the OU in its RDNSequence.
    if ([SGASN1 readAt:&cursor inData:tbsBody tag:&tag contents:&field]) {
        NSData *subject = [tbsBody subdataWithRange:field];
        NSUInteger s = 0;
        while ([SGASN1 readAt:&s inData:subject tag:&tag contents:&field]) {
            NSData *set = [subject subdataWithRange:field];
            NSUInteger setCursor = 0;
            NSRange sequence;
            if (![SGASN1 readAt:&setCursor inData:set tag:&tag contents:&sequence]) continue;
            NSData *pair = [set subdataWithRange:sequence];
            NSUInteger p = 0;
            NSRange oid, value;
            if ([SGASN1 readAt:&p inData:pair tag:&tag contents:&oid] &&
                [SGASN1 readAt:&p inData:pair tag:&tag contents:&value]) {
                NSData *oidData = [pair subdataWithRange:oid];
                const uint8_t ou[] = {0x55, 0x04, 0x0B};
                if (oidData.length == sizeof(ou) && memcmp(oidData.bytes, ou, sizeof(ou)) == 0) {
                    info.teamIdentifier = [[NSString alloc] initWithData:[pair subdataWithRange:value] encoding:NSUTF8StringEncoding];
                }
            }
        }
    }
    return info;
}

+ (NSDate *)dateFromASN1Time:(NSString *)time {
    if (time.length < 12) return nil;
    // UTCTime: YYMMDDHHMMSSZ (a two-digit year, 50-99 as 19xx), GeneralizedTime: YYYYMMDDHHMMSSZ.
    BOOL longYear = time.length >= 14;
    NSString *digits = [[time componentsSeparatedByCharactersInSet:NSCharacterSet.letterCharacterSet] componentsJoinedByString:@""];
    NSDateComponents *parts = [NSDateComponents new];
    NSInteger at = 0;
    if (longYear) {
        parts.year = [[digits substringWithRange:NSMakeRange(0, 4)] integerValue]; at = 4;
    } else {
        NSInteger year = [[digits substringWithRange:NSMakeRange(0, 2)] integerValue];
        parts.year = year < 50 ? 2000 + year : 1900 + year; at = 2;
    }
    if (digits.length < at + 10) return nil;
    parts.month = [[digits substringWithRange:NSMakeRange(at, 2)] integerValue];
    parts.day = [[digits substringWithRange:NSMakeRange(at + 2, 2)] integerValue];
    parts.hour = [[digits substringWithRange:NSMakeRange(at + 4, 2)] integerValue];
    parts.minute = [[digits substringWithRange:NSMakeRange(at + 6, 2)] integerValue];
    parts.second = [[digits substringWithRange:NSMakeRange(at + 8, 2)] integerValue];
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    calendar.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    return [calendar dateFromComponents:parts];
}

- (BOOL)expired {
    return self.expiration && [self.expiration compare:NSDate.date] == NSOrderedAscending;
}

@end

#pragma mark - profile

@implementation SGProvisioningProfile

// A .mobileprovision is a CMS SignedData around the XML plist. The plist is kept whole, so the
// shortest read is to take it out by its own markers rather than to verify the wrapper.
+ (instancetype)profileWithData:(NSData *)data {
    if (!data.length) return nil;
    NSRange open = [data rangeOfData:[@"<?xml" dataUsingEncoding:NSUTF8StringEncoding] options:0 range:NSMakeRange(0, data.length)];
    NSRange close = [data rangeOfData:[@"</plist>" dataUsingEncoding:NSUTF8StringEncoding] options:NSDataSearchBackwards range:NSMakeRange(0, data.length)];
    if (open.location == NSNotFound || close.location == NSNotFound || close.location < open.location) return nil;
    NSRange range = NSMakeRange(open.location, NSMaxRange(close) - open.location);
    id plist = [NSPropertyListSerialization propertyListWithData:[data subdataWithRange:range] options:0 format:NULL error:NULL];
    if (![plist isKindOfClass:NSDictionary.class]) return nil;

    SGProvisioningProfile *profile = [SGProvisioningProfile new];
    profile.name = plist[@"Name"];
    profile.appIDName = plist[@"AppIDName"];
    profile.UUID = plist[@"UUID"];
    profile.teamIdentifiers = plist[@"TeamIdentifier"];
    profile.provisionedDevices = plist[@"ProvisionedDevices"];
    profile.entitlements = plist[@"Entitlements"];
    profile.developerCertificates = plist[@"DeveloperCertificates"];
    profile.expiration = plist[@"ExpirationDate"];
    if (![profile.name isKindOfClass:NSString.class]) profile.name = profile.appIDName;
    return profile;
}

- (BOOL)expired {
    return self.expiration && [self.expiration compare:NSDate.date] == NSOrderedAscending;
}

- (BOOL)hasProvisionedDevices {
    return self.provisionedDevices.count > 0;
}

@end

#pragma mark - identity and material

@implementation SGSigningIdentity

+ (instancetype)identityWithIdentity:(SecIdentityRef)identity {
    if (!identity) return nil;
    SGSigningIdentity *signing = [SGSigningIdentity new];
    signing->_identity = (SecIdentityRef)CFRetain(identity);
    SecCertificateRef certificate = NULL;
    if (SecIdentityCopyCertificate(identity, &certificate) == errSecSuccess && certificate) {
        signing->_certificate = certificate;   // already retained by the copy
        signing.info = [SGCertificateInfo infoWithCertificate:certificate];
    }
    return signing;
}

- (void)dealloc {
    if (_certificate) CFRelease(_certificate);
    if (_identity) CFRelease(_identity);
}

@end

@implementation SGSigningMaterial

+ (instancetype)materialWithP12:(NSData *)p12 password:(NSString *)password profile:(NSData *)profile error:(NSError **)error {
    if (!p12.length) {
        if (error) *error = signingError(SGBundleSignerErrorNeedsDevice, @"Add the .p12 you signed Spotify with.");
        return nil;
    }
    NSDictionary *options = @{(__bridge NSString *)kSecImportExportPassphrase: password ?: @""};
    CFArrayRef items = NULL;
    OSStatus status = SecPKCS12Import((__bridge CFDataRef)p12, (__bridge CFDictionaryRef)options, &items);
    if (status != errSecSuccess || !items || CFArrayGetCount(items) == 0) {
        if (items) CFRelease(items);
        NSString *message = status == errSecAuthFailed ? @"That password doesn't open the .p12."
                                                       : @"The .p12 has no certificate with a private key.";
        if (error) *error = signingError(SGBundleSignerErrorNeedsDevice, message);
        return nil;
    }
    NSDictionary *item = (__bridge_transfer NSDictionary *)items;   // takes the array with it
    SecIdentityRef identity = (__bridge SecIdentityRef)item[(__bridge NSString *)kSecImportItemIdentity];
    SGSigningMaterial *material = [SGSigningMaterial new];
    material.password = password;
    material.identity = [SGSigningIdentity identityWithIdentity:identity];
    material.profile = [SGProvisioningProfile profileWithData:profile];
    if (!material.profile) {
        if (error) *error = signingError(SGBundleSignerErrorNeedsDevice, @"The provisioning profile couldn't be read. Import it again.");
        return nil;
    }
    return material;
}

@end

#pragma mark - bundle signing

@implementation SGBundleSigner

// A thin 64-bit Mach-O starts with MH_MAGIC_64 and its load commands follow the header.
+ (BOOL)isMachO64:(NSData *)binary {
    if (binary.length < sizeof(struct mach_header_64)) return NO;
    const struct mach_header_64 *header = binary.bytes;
    return header->magic == MH_MAGIC_64 && header->cputype == CPU_TYPE_ARM64;
}

// LC_ENCRYPTION_INFO_64 carries cryptid: 0 means the binary was decrypted already.
+ (BOOL)isDecrypted:(NSData *)binary {
    if (![self isMachO64:binary]) return NO;
    const struct mach_header_64 *header = binary.bytes;
    const uint8_t *bytes = binary.bytes;
    NSUInteger offset = sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < header->ncmds && offset + sizeof(struct load_command) <= binary.length; i++) {
        const struct load_command *command = (const struct load_command *)(bytes + offset);
        if (command->cmd == LC_ENCRYPTION_INFO_64) {
            const struct encryption_info_command_64 *info = (const struct encryption_info_command_64 *)command;
            return info->cryptid == 0;
        }
        offset += command->cmdsize;
    }
    return YES;
}

// Signing needs an LC_CODE_SIGNATURE whose data is large enough for the new blob; without one the
// binary has to be linked again with one.
+ (BOOL)hasSignatureRoom:(NSData *)binary {
    if (![self isMachO64:binary]) return NO;
    const struct mach_header_64 *header = binary.bytes;
    const uint8_t *bytes = binary.bytes;
    NSUInteger offset = sizeof(struct mach_header_64);
    for (uint32_t i = 0; i < header->ncmds && offset + sizeof(struct load_command) <= binary.length; i++) {
        const struct load_command *command = (const struct load_command *)(bytes + offset);
        if (command->cmd == LC_CODE_SIGNATURE) {
            const struct linkedit_data_command *signature = (const struct linkedit_data_command *)command;
            return signature->datasize > 0 && (NSUInteger)signature->dataoff + signature->datasize <= binary.length;
        }
        offset += command->cmdsize;
    }
    return NO;
}

- (BOOL)signBinaryAtURL:(NSURL *)url bundleIdentifier:(NSString *)bundleIdentifier error:(NSError **)error {
    NSData *binary = [NSData dataWithContentsOfURL:url options:0 error:error];
    if (!binary) return NO;
    if (![SGBundleSigner isMachO64:binary]) {
        if (error) *error = signingError(SGBundleSignerErrorNot64Bit, [NSString stringWithFormat:@"%@ isn't a 64-bit iOS binary.", url.lastPathComponent]);
        return NO;
    }
    if (![SGBundleSigner isDecrypted:binary]) {
        if (error) *error = signingError(SGBundleSignerErrorEncrypted, @"This IPA is still encrypted. Add a decrypted copy.");
        return NO;
    }
    if (![SGBundleSigner hasSignatureRoom:binary]) {
        if (error) *error = signingError(SGBundleSignerErrorNoRoom, [NSString stringWithFormat:@"%@ has no room for a signature.", url.lastPathComponent]);
        return NO;
    }
    if (!self.material.identity) {
        if (error) *error = signingError(SGBundleSignerErrorNeedsDevice, @"The certificate's private key couldn't be read. Import the .p12 again.");
        return NO;
    }
    // The CMS signature over the code directory is written with the private key, which is a step of
    // the device (the keychain holds it and iOS refuses the ad-hoc path). Everything that can be
    // checked before it has been, so the caller learns why it cannot go on rather than getting a
    // half-signed app.
    if (error) *error = signingError(SGBundleSignerErrorNeedsDevice, @"Signing the binary is done on the device.");
    return NO;
}

@end
